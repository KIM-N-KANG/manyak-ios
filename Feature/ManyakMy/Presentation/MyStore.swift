import ManyakAnalytics
import ManyakCommon
import Observation

public enum MyIntent: Sendable {
    /// 화면이 보였습니다. 가려졌다 다시 보이면 마이 탭 루트 표시로 보고 회원 정보를 다시 읽습니다.
    case appeared
    /// 화면이 가려졌습니다. 다른 탭으로 옮겼거나 하위 화면을 쌓았습니다.
    case disappeared
    /// 장면이 백그라운드로 갔습니다. 알림 센터처럼 `inactive`에만 머무는 전환은 보내지 않습니다.
    case enteredBackground
    /// 장면이 다시 활성이 됐습니다. 화면이 보이는 중이면 회원 정보를 다시 읽습니다.
    case becameActive
    /// 프로필 조회 실패 자리의 다시 시도입니다.
    case retryProfile
    /// 게스트 머리글의 로그인입니다. 로그인 화면은 앱이 띄웁니다.
    case loginTapped
    /// 이프 카드나 게스트의 이프 충전 행입니다. 이동은 화면이 콜백으로 합니다.
    case chargeTapped
    case logout
    /// 화면 섹션의 테마 변경 메뉴에서 고른 값입니다.
    case selectTheme(ThemeMode)
    /// 연동 계정 줄의 점선 버튼입니다. 연동 확인창을 엽니다.
    case requestLink(AuthProvider)
    /// 확인창의 연동하기입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirmLink(AuthProvider)
    case dismissLink
    /// 다른 회원에 연동된 계정 안내의 확인입니다.
    case dismissLinkedToOtherUser
}

public enum MyEvent: Sendable {
    case inputsChanged(MyInputs)
    case themeModeChanged(ThemeMode)
    case logoutStarted
    case linkTargetChanged(AuthProvider?)
    case linkStarted
    case linkFinished(showsLinkedToOtherUser: Bool)
    case linkedToOtherUserDismissed
}

public enum MyEffect: Equatable, Sendable {
    case linked(AuthProvider)
    case alreadyLinked
    case linkFailed
}

/// 마이가 앱 수명 저장소에서 비추는 값입니다.
public struct MyInputs: Equatable, Sendable {
    var isMember: Bool
    var profile: MemberProfile?
    var isRefreshing: Bool
    var lastRefreshFailed: Bool
    var inviteReward: Int?
}

public struct MyState: Equatable, Sendable {
    var inputs: MyInputs
    var themeMode = ThemeMode.system
    var isLoggingOut = false
    /// 확인창을 연 연동 대상입니다.
    var linkTarget: AuthProvider?
    /// 제공자 화면 두 번과 요청 두 번이 끝날 때까지입니다. 확인창은 닫혀 있습니다.
    var isLinking = false
    var showsLinkedToOtherUser = false
    /// `CFBundleShortVersionString`입니다. 모르면 "알 수 없음"을 보입니다.
    let appVersion: String?

    var profile: MemberProfile? {
        inputs.profile
    }

    var isMember: Bool {
        inputs.isMember
    }

    var header: MyProfileHeaderModel {
        guard inputs.isMember else { return .guest }
        if let profile = inputs.profile {
            return .loaded(profile)
        }
        // 앱 시작의 조회처럼 이 화면이 시작하지 않은 조회의 실패도 같은 자리에 보입니다.
        if inputs.lastRefreshFailed, !inputs.isRefreshing {
            return .failed
        }
        return .loading
    }
}

/// 프로필 머리글이 그릴 상태입니다.
enum MyProfileHeaderModel: Equatable {
    case guest
    case loading
    case failed
    case loaded(MemberProfile)
}

/// 마이 탭 루트의 Store입니다. 회원 정보의 정본은 `MemberProfileRepository`이고 이 Store는 그 값을 비춥니다.
///
/// 다시 읽는 계기는 마이 탭 루트 표시입니다. 탭 선택, 하위 화면에서 루트로 복귀, 마이가 보이는 중의 포그라운드
/// 복귀가 해당하고, 직전 조회 성공 뒤 5초 안이면 생략합니다. 보이는 동안 다시 불린 `onAppear`는 계기가 아닙니다.
/// 게스트는 회원 정보를 읽지 않습니다. 보는 동안 회원이 되면 셸이 읽은 값을 그대로 비춥니다.
@MainActor
public final class MyStore: MviStore<MyIntent, MyEvent, MyState, MyEffect> {
    private enum Work: Hashable {
        case inputs
        case refresh
        case logout
        case link
        case theme
    }

    private let profiles: any MemberProfileSource
    private let linker: any AccountLinking
    private let themes: any ThemeModeAccess
    private let policy: any CreditPolicyAccess
    private let analytics: any AnalyticsTracking
    private let isMember: @MainActor () -> Bool
    private let signOut: @Sendable () async -> Void
    private var hasAppeared = false
    private var isVisible = false
    private var wentToBackground = false
    /// 로그아웃은 되돌리지 않습니다. 정리가 끝나거나 실패하면 루트가 이 화면을 버리므로 잠금을 풀지 않습니다.
    private var isLoggingOut = false

    /// - Parameters:
    ///   - isMember: 지금 회원인지입니다. 화면을 보는 동안 로그인할 수 있어 관찰합니다.
    ///   - signOut: 세션 종료 조정자의 사용자 로그아웃입니다. 정리가 끝나 메인 화면이 새로 만들어질 때까지 돌아오지 않습니다.
    public convenience init(
        profiles: MemberProfileRepository,
        linker: AccountLinker,
        themes: any ThemeModeAccess,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking,
        appVersion: String?,
        isMember: @escaping @MainActor () -> Bool,
        signOut: @escaping @Sendable () async -> Void
    ) {
        self.init(
            source: profiles,
            linker: linker,
            themes: themes,
            policy: policy,
            analytics: analytics,
            appVersion: appVersion,
            isMember: isMember,
            signOut: signOut
        )
    }

    init(
        source profiles: any MemberProfileSource,
        linker: any AccountLinking,
        themes: any ThemeModeAccess,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking,
        appVersion: String?,
        isMember: @escaping @MainActor () -> Bool,
        signOut: @escaping @Sendable () async -> Void
    ) {
        self.profiles = profiles
        self.linker = linker
        self.themes = themes
        self.policy = policy
        self.analytics = analytics
        self.isMember = isMember
        self.signOut = signOut
        super.init(
            initialState: MyState(
                inputs: MyInputs(
                    isMember: isMember(),
                    profile: profiles.profile,
                    isRefreshing: profiles.isRefreshing,
                    lastRefreshFailed: profiles.lastRefreshFailed,
                    inviteReward: policy.policy?.inviteReward
                ),
                themeMode: themes.themeMode,
                appVersion: appVersion
            )
        )
    }

    public override func handle(_ intent: MyIntent) async {
        switch intent {
        case .appeared:
            guard !isVisible else { return }
            isVisible = true
            if !hasAppeared {
                hasAppeared = true
                analytics.track(.accountViewed)
                observeInputs()
                observeTheme()
            }
            refreshForDisplay()
        case .disappeared:
            isVisible = false
        case .enteredBackground:
            wentToBackground = true
        case .becameActive:
            guard wentToBackground else { return }
            wentToBackground = false
            if isVisible {
                refreshForDisplay()
            }
        case .retryProfile:
            refresh(forDisplay: false)
        case .loginTapped:
            analytics.track(.accountLoginButtonClicked)
        case .chargeTapped:
            analytics.track(.accountCreditChargeButtonClicked)
        case .logout:
            logout()
        case .selectTheme(let mode):
            themes.setThemeMode(mode)
        case .requestLink, .confirmLink, .dismissLink, .dismissLinkedToOtherUser:
            await handleLink(intent)
        }
    }

    private func handleLink(_ intent: MyIntent) async {
        switch intent {
        case .requestLink(let target):
            // 진행 중에는 확인창을 다시 열지 않으므로 시도로 기록하지 않습니다.
            guard !isRunning(Work.link) else { return }
            analytics.track(.accountLinkAccountButtonClicked(target))
            dispatch(.linkTargetChanged(target))
        case .confirmLink(let target):
            // 현재 제공자는 앞서 받은 프로필이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            link(target)
        case .dismissLink:
            guard !isRunning(Work.link) else { return }
            dispatch(.linkTargetChanged(nil))
        case .dismissLinkedToOtherUser:
            dispatch(.linkedToOtherUserDismissed)
        default:
            break
        }
    }

    public override nonisolated static func reduce(_ state: MyState, _ event: MyEvent) -> MyState {
        var state = state
        switch event {
        case .inputsChanged(let inputs):
            state.inputs = inputs
        case .themeModeChanged(let mode):
            state.themeMode = mode
        case .logoutStarted:
            state.isLoggingOut = true
        case .linkTargetChanged(let target):
            guard !state.isLinking else { break }
            state.linkTarget = target
        case .linkStarted:
            state.isLinking = true
        case .linkFinished(let showsLinkedToOtherUser):
            state.isLinking = false
            state.linkTarget = nil
            state.showsLinkedToOtherUser = showsLinkedToOtherUser
        case .linkedToOtherUserDismissed:
            state.showsLinkedToOtherUser = false
        }
        return state
    }

    /// 충전 화면이나 초대 성공처럼 다른 곳에서 회원 정보를 다시 읽어도 같은 값을 보이게 저장소를 관찰합니다.
    private func observeInputs() {
        let profiles = profiles
        let policy = policy
        let isMember = isMember
        let inputs = Observations {
            MyInputs(
                isMember: isMember(),
                profile: profiles.profile,
                isRefreshing: profiles.isRefreshing,
                lastRefreshFailed: profiles.lastRefreshFailed,
                inviteReward: policy.policy?.inviteReward
            )
        }
        launch(Work.inputs) { output throws(CancellationError) in
            for await value in inputs {
                await output.send(.inputsChanged(value))
            }
        }
    }

    private func observeTheme() {
        let themes = themes
        launch(Work.theme) { output throws(CancellationError) in
            for await mode in themes.themeModes() {
                await output.send(.themeModeChanged(mode))
            }
        }
    }

    private func refreshForDisplay() {
        refresh(forDisplay: true)
    }

    /// 화면 표시의 다시 읽기는 저장소가 간격을 봅니다. 다시 시도는 간격과 관계없이 읽습니다.
    /// 실패는 저장소가 기록하므로 결과를 따로 보내지 않습니다.
    private func refresh(forDisplay: Bool) {
        guard isMember() else { return }
        let profiles = profiles
        launch(Work.refresh, policy: .restart) { _ throws(CancellationError) in
            if forDisplay {
                try await profiles.refreshForDisplay()
            } else {
                try await profiles.refresh()
            }
        }
    }

    /// 재인증은 이미 연동된 첫 제공자로 합니다. 프로필을 아직 받지 못했으면 시작하지 않습니다.
    /// 연동 결과의 정본은 프로필이라 칩을 미리 더하지 않고 다시 읽습니다.
    private func link(_ target: AuthProvider) {
        guard let current = state.profile?.linkedProviders.first else { return }
        let linker = linker
        let profiles = profiles
        let started = launch(Work.link) { output throws(CancellationError) in
            let result = try await linker.link(current: current, target: target)
            var showsLinkedToOtherUser = false
            switch result {
            case .success:
                await output.emit(.linked(target))
                _ = try await profiles.refresh()
            case .failure(let error):
                switch AccountLinkFailure(error) {
                case .cancelled:
                    break
                case .alreadyLinked:
                    // 서버 상태가 화면과 다르다는 뜻이라 표시를 맞춥니다.
                    await output.emit(.alreadyLinked)
                    _ = try await profiles.refresh()
                case .linkedToOtherUser:
                    showsLinkedToOtherUser = true
                case .failed:
                    await output.emit(.linkFailed)
                }
            }
            await output.send(.linkFinished(showsLinkedToOtherUser: showsLinkedToOtherUser))
        }
        if started {
            dispatch(.linkStarted)
        }
    }

    /// 종료를 시작하기 전에 기록해야 로그아웃 행동이 이전 회원 식별자에 남습니다.
    private func logout() {
        guard !isLoggingOut else { return }
        isLoggingOut = true
        analytics.track(.accountLogoutButtonClicked)
        dispatch(.logoutStarted)
        let signOut = signOut
        launch(Work.logout) { _ throws(CancellationError) in
            await signOut()
        }
    }
}
