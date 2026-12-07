import Foundation
import ManyakCommon

/// 지금 세션을 Apple로 로그인했으면 그 Apple 사용자 식별자를 회원 suite에 둡니다. 인증 철회 확인이 읽습니다.
///
/// 회원 suite는 종료 정리가 통째로 지우므로 로그아웃하면 함께 사라집니다. 다른 제공자로 로그인하면 지웁니다.
public struct AppleSignInRecord: @unchecked Sendable {
    // UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
    private let defaults: UserDefaults

    /// 바꾸면 이미 Apple로 로그인한 회원은 다시 로그인할 때까지 인증 철회 확인을 받지 않습니다.
    static let userIDKey = "auth.apple_user_id"

    /// `defaults`는 회원 suite입니다.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var userID: String? {
        defaults.string(forKey: Self.userIDKey)
    }

    /// 저장하려는 세션의 Apple 사용자 식별자를 남기고, Apple이 아니면 지웁니다.
    func record(appleUserID: String?) {
        if let appleUserID {
            defaults.set(appleUserID, forKey: Self.userIDKey)
        } else {
            defaults.removeObject(forKey: Self.userIDKey)
        }
    }
}

/// Apple 로그인의 인증 상태를 묻는 포트입니다. 앱 타깃이 AuthenticationServices로 구현하고 테스트는 대역을 넣습니다.
public protocol AppleCredentialStates: Sendable {
    /// `userID`의 Apple 로그인 인증이 철회됐는지입니다. 확인하지 못했거나 다른 상태이면 `false`입니다.
    func isRevoked(userID: String) async -> Bool
    /// 시스템이 이 앱의 Apple 로그인 인증 철회를 알릴 때마다 값이 옵니다.
    func revocations() -> AsyncStream<Void>
}

/// Apple로 로그인한 세션에서 Apple 로그인 인증이 철회되면 세션을 끝냅니다.
///
/// 다른 제공자로 로그인한 세션은 Apple 계정을 연동했어도 확인하지 않습니다. 종료는 재발급 거절과 같은 종료 요청이라
/// 로그인 화면에 다시 로그인하라는 안내가 남습니다.
public struct AppleCredentialWatch: Sendable {
    private let gate: SessionGate
    private let record: AppleSignInRecord
    private let states: any AppleCredentialStates

    public init(gate: SessionGate, record: AppleSignInRecord, states: any AppleCredentialStates) {
        self.gate = gate
        self.record = record
        self.states = states
    }

    /// 회원 세션이 열릴 때마다 상태를 확인하고 철회 알림을 받습니다. 앱 수명 동안 한 번 부릅니다.
    public func run() async {
        await withDiscardingTaskGroup { group in
            group.addTask {
                for await state in await gate.states() where state == .member {
                    await check(revoked: false)
                }
            }
            group.addTask {
                for await _ in states.revocations() {
                    await revocationReceived()
                }
            }
        }
    }

    /// 앱이 다시 앞으로 왔을 때 부릅니다. 떠나 있는 동안 철회됐으면 알림이 오지 않을 수 있습니다.
    public func check() async {
        await check(revoked: false)
    }

    /// 철회 알림은 상태를 다시 묻지 않고 철회로 봅니다.
    func revocationReceived() async {
        await check(revoked: true)
    }

    /// 확인하는 사이 세션이 바뀌었으면 종료 요청은 세대가 맞지 않아 버려집니다.
    private func check(revoked: Bool) async {
        guard await gate.state == .member, let work = await gate.begin(), let userID = record.userID else { return }
        if !revoked {
            guard await states.isRevoked(userID: userID) else { return }
        }
        await gate.requestTermination(.reauthenticationRequired, for: work)
    }
}
