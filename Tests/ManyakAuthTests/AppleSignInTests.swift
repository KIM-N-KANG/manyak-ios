import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

/// 정해 둔 철회 여부를 돌려주고 철회 알림을 테스트가 보내는 대역입니다. 물어본 사용자 식별자를 기록합니다.
final class FakeAppleCredentialStates: AppleCredentialStates {
    private let revoked: Bool
    private let asked = Mutex<[String]>([])
    private let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init(revoked: Bool) {
        self.revoked = revoked
        (stream, continuation) = AsyncStream.makeStream(of: Void.self)
    }

    var askedUserIDs: [String] {
        asked.withLock { $0 }
    }

    func postRevocation() {
        continuation.yield()
    }

    func isRevoked(userID: String) async -> Bool {
        asked.withLock { $0.append(userID) }
        return revoked
    }

    func revocations() -> AsyncStream<Void> {
        stream
    }
}

@Suite("Apple nonce와 SDK 결과 변환")
struct AppleCredentialTests {
    @Test("nonce 해시는 원문을 UTF-8로 SHA-256 한 소문자 16진 문자열이다")
    func nonceHash() {
        #expect(
            AppleNonce(raw: "abc").hashed == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        #expect(AppleNonce(raw: "").hashed == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    @Test("새 nonce는 요청마다 다르고 URL에 안전한 43자다")
    func randomNonce() {
        let first = AppleNonce.random().raw
        let second = AppleNonce.random().raw
        #expect(first != second)
        #expect(first.count == 43)
        #expect(first.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    @Test("Apple 결과의 토큰, 코드와 사용자 식별자를 증명에 싣고 원문 nonce를 남긴다")
    func appleSuccess() throws {
        let nonce = AppleNonce(raw: "raw-nonce")

        let credential = try ProviderSDKResult.apple(
            identityToken: Data("apple-token".utf8),
            authorizationCode: Data("apple-code".utf8),
            userID: "apple-user",
            nonce: nonce,
            error: nil
        ).get()

        #expect(
            credential
                == .apple(
                    identityToken: "apple-token",
                    nonce: nonce,
                    authorizationCode: "apple-code",
                    userID: "apple-user"
                )
        )
        #expect(credential.nonce == "raw-nonce")
    }

    @Test("인가 코드가 없어도 로그인은 된다")
    func appleWithoutCode() throws {
        let credential = try ProviderSDKResult.apple(
            identityToken: Data("apple-token".utf8),
            authorizationCode: nil,
            userID: "apple-user",
            nonce: AppleNonce(raw: "n"),
            error: nil
        ).get()

        #expect(credential.authorizationCode == nil)
    }

    @Test("취소는 안내 없는 취소, 다른 오류와 빈 토큰은 Apple 제공자 실패다")
    func appleFailures() {
        let nonce = AppleNonce(raw: "n")
        #expect(
            ProviderSDKResult.apple(
                identityToken: nil,
                authorizationCode: nil,
                userID: nil,
                nonce: nonce,
                error: AppleSignInCancelled()
            ).failure == .providerCancelled
        )
        #expect(
            ProviderSDKResult.apple(
                identityToken: nil,
                authorizationCode: nil,
                userID: nil,
                nonce: nonce,
                error: NSError(domain: "com.apple.AuthenticationServices.AuthorizationError", code: 1000)
            ).failure
                == .providerFailed(
                    provider: .apple,
                    diagnostic: "com.apple.AuthenticationServices.AuthorizationError#1000"
                )
        )
        #expect(
            ProviderSDKResult.apple(
                identityToken: Data(),
                authorizationCode: nil,
                userID: "apple-user",
                nonce: nonce,
                error: nil
            ).failure == .providerFailed(provider: .apple, diagnostic: "missing-id-token")
        )
    }
}

@Suite("Apple 로그인 인증 철회")
struct AppleCredentialWatchTests {
    private let gate = SessionGate(clock: ManualClock())
    private let record = makeAppleSignInRecord()

    @Test("Apple로 로그인한 회원의 인증이 철회됐으면 다시 로그인 안내로 종료를 요청한다")
    func revokedAppleSessionRequestsTermination() async throws {
        await gate.publish(.member)
        record.record(appleUserID: "apple-user")
        let states = FakeAppleCredentialStates(revoked: true)

        await AppleCredentialWatch(gate: gate, record: record, states: states).check()

        #expect(states.askedUserIDs == ["apple-user"])
        var requests = gate.terminationRequests.makeAsyncIterator()
        #expect(await requests.next()?.notice == .reauthenticationRequired)
    }

    @Test("철회되지 않았으면 세션을 유지한다")
    func authorizedSessionContinues() async throws {
        await gate.publish(.member)
        record.record(appleUserID: "apple-user")
        let states = FakeAppleCredentialStates(revoked: false)

        await AppleCredentialWatch(gate: gate, record: record, states: states).check()

        #expect(states.askedUserIDs == ["apple-user"])
        #expect(await gate.begin() != nil)
    }

    @Test("다른 제공자로 로그인한 세션은 철회 알림을 받아도 확인하지 않고 유지한다")
    func otherProviderSessionIgnoresRevocation() async throws {
        await gate.publish(.member)
        let states = FakeAppleCredentialStates(revoked: true)
        let watch = AppleCredentialWatch(gate: gate, record: record, states: states)
        let running = Task { await watch.run() }
        defer { running.cancel() }

        states.postRevocation()
        await watch.check()

        #expect(states.askedUserIDs.isEmpty)
        #expect(await gate.begin() != nil)
    }

    @Test("로그인 화면 상태에서는 확인하지 않는다")
    func guestIsNotChecked() async throws {
        await gate.reopen(notice: nil)
        record.record(appleUserID: "apple-user")
        let states = FakeAppleCredentialStates(revoked: true)

        await AppleCredentialWatch(gate: gate, record: record, states: states).check()

        #expect(states.askedUserIDs.isEmpty)
    }

    @Test("Apple 세션에서 철회 알림을 받으면 상태를 묻지 않고 종료를 요청한다")
    func revocationNotificationEndsAppleSession() async throws {
        await gate.publish(.member)
        record.record(appleUserID: "apple-user")
        let states = FakeAppleCredentialStates(revoked: false)
        let watch = AppleCredentialWatch(gate: gate, record: record, states: states)
        let running = Task { await watch.run() }
        defer { running.cancel() }

        states.postRevocation()

        var requests = gate.terminationRequests.makeAsyncIterator()
        #expect(await requests.next()?.notice == .reauthenticationRequired)
    }

    @Test("회원 세션이 열리면 바로 상태를 확인한다")
    func memberPublicationTriggersCheck() async throws {
        await gate.reopen(notice: nil)
        record.record(appleUserID: "apple-user")
        let states = FakeAppleCredentialStates(revoked: true)
        let running = Task { await AppleCredentialWatch(gate: gate, record: record, states: states).run() }
        defer { running.cancel() }

        await gate.publish(.member)

        var requests = gate.terminationRequests.makeAsyncIterator()
        #expect(await requests.next()?.notice == .reauthenticationRequired)
        #expect(states.askedUserIDs.first == "apple-user")
    }
}
