import ManyakAuth
import ManyakNavigation
import Testing

@testable import Manyak

/// 회원 판정과 로그인 화면, 로그인 뒤 이어 갈 일입니다. 덮개의 나타남과 내려감은 화면 대신 테스트가 알립니다.
@MainActor
@Suite("회원 판정과 로그인 화면")
struct MemberAccessTests {
    private final class Consent {
        var isSatisfied = false
    }

    private let consent = Consent()
    private let access: MemberAccess

    init() {
        access = MemberAccess { [consent] in consent.isSatisfied }
    }

    /// 게스트가 로그인 화면을 열어 덮개가 다 올라온 상태입니다.
    private func openLogin(then onSignedIn: @escaping @MainActor () -> Void = {}) {
        access.sessionChanged(.guest(notice: nil))
        access.requestLogin(then: onSignedIn)
        access.loginAppeared()
    }

    /// 로그인과 필수 동의를 모두 마칩니다.
    private func becomeMember() {
        access.sessionChanged(.member)
        access.serverConsentChanged(true)
        consent.isSatisfied = true
    }

    @Test("세션, 서버 동의와 동의 Store가 모두 끝나야 회원이다")
    func membership() {
        #expect(!access.isMember)
        access.sessionChanged(.member)
        #expect(!access.isMember)
        access.serverConsentChanged(true)
        #expect(!access.isMember)
        consent.isSatisfied = true
        #expect(access.isMember)

        access.serverConsentChanged(false)
        #expect(!access.isMember)
    }

    @Test("게스트는 메인 화면, 저장 세션은 동의를 확인할 때까지 시작 화면이다")
    func roots() {
        #expect(access.root == .startup)
        access.sessionChanged(.guest(notice: nil))
        #expect(access.root == .main)
        access.sessionChanged(.cleanupFailed)
        #expect(access.root == .cleanupFailed)

        access.sessionChanged(.pending)
        access.sessionChanged(.member)
        #expect(access.root == .startup)
        access.serverConsentChanged(true)
        consent.isSatisfied = true
        #expect(access.root == .main)
        // 동의가 철회되면 세션이 남아 있어도 시작 화면에서 다시 확인합니다.
        access.serverConsentChanged(false)
        #expect(access.root == .startup)
    }

    @Test("로그인 화면에서 로그인하면 동의를 확인하는 동안에도 메인 화면과 그 정체성이 그대로다")
    func mainStaysWhileSigningIn() {
        openLogin()
        access.sessionChanged(.member)
        #expect(access.root == .main)

        becomeMember()
        access.finishLogin()
        #expect(access.root == .main)
        access.loginDismissed()
        #expect(access.root == .main)
        #expect(access.endedSessions == 0)
    }

    @Test("이어 갈 일은 로그인과 동의를 마치고 덮개가 다 내려간 뒤 한 번만 실행한다")
    func continuesAfterDismissal() {
        var runs = 0
        openLogin { runs += 1 }
        // 동의를 마치기 전에는 닫지 않습니다.
        access.sessionChanged(.member)
        access.finishLogin()
        #expect(access.loginRequest != nil)

        becomeMember()
        access.finishLogin()
        #expect(access.loginRequest == nil)
        #expect(!access.isMemberSettled)
        #expect(runs == 0)

        access.loginDismissed()
        #expect(runs == 1)
        #expect(access.isMemberSettled)
        access.finishLogin()
        access.loginDismissed()
        #expect(runs == 1)
    }

    @Test("X로 닫으면 이어 갈 일을 버려 나중에 다른 길로 로그인해도 실행하지 않는다")
    func closeDiscardsContinuation() {
        var runs = 0
        openLogin { runs += 1 }
        access.closeLogin()
        access.loginDismissed()
        #expect(access.loginRequest == nil)

        access.requestLogin()
        access.loginAppeared()
        becomeMember()
        access.finishLogin()
        access.loginDismissed()
        #expect(runs == 0)
    }

    @Test("가입 동의를 거절하면 로그인 화면은 그대로 두고 이어 갈 일만 버린다")
    func declinedSignupDiscardsContinuation() {
        var runs = 0
        openLogin { runs += 1 }
        let request = access.loginRequest?.id
        access.discardContinuation()
        #expect(request != nil && access.loginRequest?.id == request)

        becomeMember()
        access.finishLogin()
        access.loginDismissed()
        #expect(runs == 0)
        #expect(access.isMemberSettled)
    }

    @Test("로그인 화면을 닫는 사이 세션이 끝나면 이어 갈 일을 실행하지 않는다")
    func sessionEndDiscardsContinuation() {
        var runs = 0
        openLogin { runs += 1 }
        becomeMember()
        access.finishLogin()
        access.sessionChanged(.pending)
        access.loginDismissed()

        #expect(runs == 0)
        #expect(access.loginRequest == nil)
    }

    @Test("동의를 거절해 세션이 끝나면 로그인 화면을 닫고 새 정체성의 게스트 화면으로 간다")
    func declinedConsentEndsSession() {
        openLogin()
        access.sessionChanged(.member)
        access.sessionChanged(.pending)
        #expect(access.loginRequest == nil)
        #expect(access.endedSessions == 1)
        access.loginDismissed()

        access.sessionChanged(.guest(notice: nil))
        #expect(access.root == .main)
        #expect(access.loginRequest == nil)
    }

    @Test("이유가 있는 세션 종료는 게스트 화면 위에 로그인 화면을 한 번 띄우고 이유가 지워져도 다시 띄우지 않는다")
    func expiredSessionOpensLogin() {
        becomeMember()
        access.sessionChanged(.pending)
        access.sessionChanged(.guest(notice: .reauthenticationRequired))
        #expect(access.root == .main)
        #expect(access.loginRequest != nil)

        access.loginAppeared()
        access.closeLogin()
        access.loginDismissed()
        access.sessionChanged(.guest(notice: nil))
        #expect(access.loginRequest == nil)
    }

    @Test("로그인 화면이 열려 있는 동안의 요청과 이유는 처음 이어 갈 일을 바꾸지 않는다")
    func ignoresRequestsWhileOpen() {
        var continued: [String] = []
        openLogin { continued.append("first") }
        access.requestLogin { continued.append("second") }
        access.sessionChanged(.guest(notice: .signupExpired))
        becomeMember()
        access.finishLogin()
        access.loginDismissed()

        #expect(continued == ["first"])
    }

    @Test("로그인 화면이 내려가는 동안 들어온 요청은 다 내려간 뒤 띄운다")
    func queuesRequestWhileDismissing() {
        openLogin()
        access.closeLogin()
        access.requestLogin()
        #expect(access.loginRequest == nil)

        access.loginDismissed()
        #expect(access.loginRequest != nil)
    }

    @Test("이미 회원이면 로그인 화면 없이 바로 이어 간다")
    func memberContinuesImmediately() {
        var runs = 0
        becomeMember()
        access.requestLogin { runs += 1 }
        #expect(runs == 1)
        #expect(access.loginRequest == nil)
    }

    @Test("게스트가 회원 화면을 열려 하면 거절하고 로그인 화면을 연다")
    func routesNeedMembership() {
        access.sessionChanged(.guest(notice: nil))
        #expect(access.allows([.noticeList, .noticeDetail(noticeId: "n")]))
        #expect(access.loginRequest == nil)
        #expect(!access.allows([.storyDetail(storyId: "s"), .chatRoom(chatId: "c")]))
        #expect(access.loginRequest != nil)

        becomeMember()
        #expect(access.allows([.chatRoom(chatId: "c")]))
    }

    @Test("게스트의 라우터는 회원 화면을 쌓지 않고, 로그인 뒤에는 쌓는다")
    func routerAsksAccess() {
        access.sessionChanged(.guest(notice: nil))
        let router = AppRouter(allows: access.allows)
        router.push([.storyDetail(storyId: "s")], in: .home)
        router.push([.personaCreate(originStoryId: "s")], in: .home)
        router.open(.stack([.creditCharge(initialTab: .purchase)]))
        #expect(router.stack(for: .home) == [.storyDetail(storyId: "s")])

        becomeMember()
        router.push([.personaCreate(originStoryId: "s")], in: .home)
        #expect(router.stack(for: .home).count == 2)
    }
}
