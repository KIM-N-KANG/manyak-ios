import Foundation
import ManyakAuth
import ManyakNavigation
import Observation

/// 세션과 동의 상태로 고르는 루트 화면입니다.
enum AppRoot: Equatable {
    /// 세션 판정 중이거나 종료 정리 중, 또는 저장 세션의 동의를 확인하는 중입니다.
    case startup
    /// 게스트와 회원이 함께 쓰는 메인 화면입니다. 로그인하는 동안에도 덮개 아래에 그대로 있습니다.
    case main
    case cleanupFailed
}

/// 로그인 화면을 연 요청입니다. 로그인 덮개의 표시 항목이면서 로그인 뒤 이어 갈 일을 들고 있습니다.
struct LoginRequest: Identifiable {
    let id = UUID()
    fileprivate(set) var onSignedIn: @MainActor () -> Void
}

/// 회원인지, 로그인 화면이 떠 있는지를 앱에서 한 곳만 압니다. 앱 조립 객체가 하나만 만듭니다.
///
/// 화면은 회원인지 따로 기억하지 않고 여기에 묻습니다. 이어 갈 일은 로그인과 동의를 모두 마쳐 닫힌 로그인 화면에서만 실행하고,
/// X, 동의 거절과 세션 종료는 버립니다. 버리지 않으면 나중에 다른 이유로 로그인했을 때 예전에 누른 채팅방이 갑자기 열립니다.
@MainActor
@Observable
final class MemberAccess {
    private(set) var session = SessionState.pending
    private(set) var isServerConsentSatisfied = false
    /// 로그인 덮개의 표시 항목입니다. 스플래시가 끝나기 전에 들어온 요청은 끝날 때까지 여기서 기다립니다.
    private(set) var loginRequest: LoginRequest?
    /// 로그인 덮개의 내용이 나타난 때부터 다 내려간 때까지 켜져 있습니다. 요청할 때 켜면 스플래시에 막혀 뜨지 않고 취소된
    /// 요청에는 내려감 알림이 오지 않아 계속 켜져 있습니다.
    private(set) var isLoginOnScreen = false
    /// 회원 세션이 끝난 횟수입니다. 메인 화면의 정체성으로 써서 앞 회원의 스택과 시트를 게스트에게 남기지 않습니다.
    private(set) var endedSessions = 0

    @ObservationIgnored private let isConsentSatisfied: @MainActor () -> Bool
    /// 닫히는 중인 로그인 화면이 다 내려간 뒤 이어 갈 일입니다.
    @ObservationIgnored private var continuation: (@MainActor () -> Void)?
    /// 로그인 화면이 내려가는 동안 들어온 다음 요청입니다. 내려가는 덮개 위에는 새 덮개를 띄울 수 없습니다.
    @ObservationIgnored private var queuedRequest: LoginRequest?

    /// - Parameter isConsentSatisfied: 동의 Store가 필수 동의의 완료를 확인했는지입니다.
    init(isConsentSatisfied: @escaping @MainActor () -> Bool) {
        self.isConsentSatisfied = isConsentSatisfied
    }

    /// 서버와 동의 Store가 모두 필수 동의의 완료를 확인한 회원입니다.
    var isMember: Bool {
        session == .member && isServerConsentSatisfied && isConsentSatisfied()
    }

    /// 로그인 화면이 떠 있거나 곧 뜹니다.
    var isLoginShown: Bool {
        loginRequest != nil || isLoginOnScreen
    }

    /// 회원이고 로그인 화면이 다 내려갔습니다. 시스템 권한 창, 알림창과 시트를 메인 화면 위에 띄워도 됩니다.
    var isMemberSettled: Bool {
        isMember && !isLoginShown
    }

    var root: AppRoot {
        switch session {
        case .pending: .startup
        case .cleanupFailed: .cleanupFailed
        case .guest: .main
        // 로그인 화면에서 온 회원은 동의를 확인하는 동안에도 덮개 아래의 화면을 지킵니다. 저장 세션은 시작 화면에서 확인합니다.
        case .member: isMember || loginRequest != nil ? .main : .startup
        }
    }

    func sessionChanged(_ newSession: SessionState) {
        let wasMember = session == .member
        session = newSession
        if wasMember, newSession != .member {
            endedSessions += 1
        }
        switch newSession {
        case .member:
            break
        case .pending, .cleanupFailed:
            closeLogin()
        case .guest(let notice):
            if wasMember { closeLogin() }
            // 세션이 사용자 의사와 관계없이 끝났습니다. 이유를 보일 곳이 로그인 화면뿐이라 한 번 띄웁니다.
            if notice != nil { requestLogin() }
        }
    }

    func serverConsentChanged(_ isSatisfied: Bool) {
        isServerConsentSatisfied = isSatisfied
    }

    /// 로그인과 동의가 필요한 일입니다. 이미 회원이면 바로 실행하고, 아니면 로그인 화면을 띄워 마친 뒤 실행합니다.
    /// 로그인 화면이 이미 열려 있으면 무시합니다.
    func requestLogin(then onSignedIn: @escaping @MainActor () -> Void = {}) {
        guard !isMember else {
            onSignedIn()
            return
        }
        guard loginRequest == nil else { return }
        let request = LoginRequest(onSignedIn: onSignedIn)
        if isLoginOnScreen {
            queuedRequest = request
        } else {
            loginRequest = request
        }
    }

    /// X와 세션 종료입니다. 이어 갈 일을 버리고 닫습니다.
    func closeLogin() {
        (loginRequest, queuedRequest, continuation) = (nil, nil, nil)
    }

    /// 가입 동의를 거절했습니다. 다른 계정으로 로그인할 수 있게 로그인 화면은 두고 이어 갈 일만 버립니다.
    func discardContinuation() {
        loginRequest?.onSignedIn = {}
    }

    /// 로그인과 동의를 마쳤습니다. 이어 갈 일은 덮개가 다 내려간 뒤 실행합니다. 내려가는 중에 시트를 띄우면 뜨지 않습니다.
    func finishLogin() {
        guard isMember, let request = loginRequest else { return }
        loginRequest = nil
        guard isLoginOnScreen else {
            request.onSignedIn()
            return
        }
        continuation = request.onSignedIn
    }

    func loginAppeared() {
        isLoginOnScreen = true
    }

    /// 로그인 덮개가 다 내려갔습니다.
    func loginDismissed() {
        isLoginOnScreen = false
        let finished = continuation
        continuation = nil
        if isMember {
            queuedRequest = nil
            finished?()
        } else if let queued = queuedRequest {
            queuedRequest = nil
            loginRequest = queued
        }
    }

    /// `routes`를 열어도 되는지입니다. 게스트가 회원 화면을 열려 하면 로그인 화면을 띄우고 `false`를 돌려줍니다.
    func allows(_ routes: [Route]) -> Bool {
        guard !isMember, routes.contains(where: \.requiresMember) else { return true }
        requestLogin()
        return false
    }
}

#if DEBUG
    extension MemberAccess {
        /// 세션과 동의 상태를 보지 않는 회원입니다. `-debugShell YES`의 셸이 씁니다.
        static var debugMember: MemberAccess {
            let access = MemberAccess { true }
            access.session = .member
            access.isServerConsentSatisfied = true
            return access
        }
    }
#endif
