import Foundation
import ManyakAnalytics
import ManyakAuth
import ManyakChat
import ManyakCommon
import ManyakCreate
import ManyakCredit
import ManyakDesignSystem
import ManyakHome
import ManyakLegal
import ManyakMy
import ManyakNetwork
import ManyakNotice
import ManyakNotification
import ManyakOnboarding
import ManyakReport
import ManyakStudio
import Observation

/// 앱 수명 객체를 한 번만 만들어 생성자로 넘기는 조립 객체입니다.
///
/// 인증 요청 계층, 토큰 포트와 재발급의 순환은 재발급을 무인증 요청 계층으로 보내고 여기서 만드는 순서로 끊습니다.
@MainActor
final class AppServices {
    let analytics: Analytics
    let providers: ProviderSDK
    let imageLoader = ManyakImageLoader()
    /// 앱 수명 객체(신고 제출기 등)도 결과를 알리므로 화면 수명이 아니라 여기서 한 번 만듭니다.
    let toast = ManyakToastCenter()
    let gate: SessionGate
    /// 앱 버전 정책과 426으로 필수 업데이트 화면과 권장 업데이트 안내를 정합니다.
    let appUpdates: AppUpdateGate
    let signIn: SocialSignIn
    /// Apple로 로그인한 세션의 인증 철회를 확인합니다.
    let appleCredentials: AppleCredentialWatch
    let consents: MemberConsentRepository
    let consentStore: ConsentStore
    /// 회원인지와 로그인 화면이 떠 있는지를 아는 한 곳입니다. 루트가 세션과 동의 상태를 넣고 화면은 읽기만 합니다.
    let access: MemberAccess
    let creditPolicy: CreditPolicyRepository
    /// 체험 잔여를 보이는 화면은 이 인스턴스를 받아야 로그아웃 정리가 같은 값을 비웁니다.
    let trials: TrialsRepository
    /// 충전 화면을 닫았다 바로 다시 열어도 5초 간격이 이어지도록 충전 Store마다 이 인스턴스를 넘깁니다.
    let creditRefreshLimiter: MemberCreditRefreshLimiter
    /// App Store 구매 적립의 한 경로입니다. 구매 탭, 거래 갱신과 미종료 거래 재전송이 같은 인스턴스를 씁니다.
    private(set) lazy var creditPurchases = makeCreditPurchases()
    let termination: SessionTerminationCoordinator
    let links: LegalDocumentLinks
    /// 기기 귀속 값이라 로그아웃 정리에 넣지 않습니다. 마이의 테마 변경도 이 인스턴스를 받습니다.
    let themeModes: ThemeModeStore
    /// 회원 정보의 기준 저장소입니다. 외부 진입은 이 프로필이 도착한 뒤 소비하고 푸시 수신자를 이 회원과 비교합니다.
    let memberProfiles: MemberProfileRepository
    /// 앱 열기 링크와 푸시 탭의 보류 칸입니다. 로그인 전에 받은 진입도 여기서 기다립니다.
    let entries = ExternalEntryInbox()
    /// 알림 센터는 위임 객체를 약하게 잡으므로 앱 수명 동안 여기서 잡아 둡니다.
    let notificationResponder: NotificationCenterDelegate
    /// 실행과 포그라운드 복귀 때 알림 센터에 남은 다른 회원의 알림을 지웁니다.
    let deliveredNotifications = DeliveredNotificationPruner()
    /// 앱이 앞에 있을 때의 알림 표시는 네트워크 없이 메모리 값으로 정하므로 회원 세션 여부와 검수 화면 관찰을 여기 둡니다.
    /// 제작 기능은 검수 결과를 기다리는 화면의 관찰 구현을 `moderation`에 넣습니다.
    let foregroundNotifications: ForegroundNotificationContext
    let clock: SystemClock
    /// 홈, 탐색과 검색의 공개 스토리 목록 요청입니다.
    let storyLists: StoryListAPI
    /// 기기 귀속 값이라 로그아웃 정리에 넣지 않습니다.
    let recentStorySearches: RecentStorySearches
    /// 채팅 입력 방식, 추천과 실시간 이미지 같은 기기 설정입니다. 로그아웃해도 남깁니다.
    let chatPreferences: ChatPreferencesStore
    /// 간편 제작 첫 진입 안내를 어디까지 마쳤는지입니다. 기기 기록이라 로그아웃해도 남깁니다.
    private(set) lazy var createTutorial = CreateTutorialStore(defaults: deviceDefaults)
    /// 채팅 요청이 성공하면 목록에 알리는 통로입니다. 요청 계층과 목록 Store가 이 인스턴스를 함께 받습니다.
    let chatListChanges = ChatListChanges()
    /// 작성자 차단과 해제를 화면이 사라져도 끝까지 보내고 `changes`로 홈, 탐색과 검색에 알립니다. 모두 이 인스턴스를 받습니다.
    let authorBlockRequests = AuthorBlockRequests()
    /// 마이와 스토리 상세가 같은 목록과 생성 항목을 보도록 앱에 하나만 둡니다.
    let personas: PersonaRepository
    /// 가입한 인증 작업이 대기를 기록하고 셸이 홈에서 안내 시트를 띄웁니다.
    let inviteOnboarding: InviteOnboardingRepository
    let storyOnboarding: StoryOnboardingRepository
    /// 신고한 화면이 사라져도 제출과 결과 안내를 끝까지 이어 갑니다. 신고를 여는 화면은 이 인스턴스를 받아야 합니다.
    let reportSubmitter: StoryReportSubmitter
    /// APNs 기기 토큰을 받아 FCM 등록 토큰을 냅니다. `GoogleService-Info.plist`가 없는 빌드는 토큰이 없습니다.
    let pushTokens: any PushTokenProviding
    /// 실행마다 회원 화면이 처음 나타날 때의 알림 권한 단계입니다. 끝나기 전에는 초대 안내를 띄우지 않습니다.
    let notificationPermission = NotificationPermissionStep(authorizer: AppServices.launchPermissionAuthorizer)
    /// 회원 세션의 FCM 토큰 등록기입니다. 메인 셸이 열고 세션 종료가 시작되면 닫습니다.
    let pushRegistrar: PushTokenRegistrar
    /// 모든 세션 종료에서 기기 토큰과 알림 센터를 정리합니다. 지우지 못한 기기 토큰은 회원이 아닐 때 다시 지웁니다.
    let pushCleanup: PushNotificationCleanup
    /// 포그라운드 복귀 때 회원 세션이 아닌지 보려고 마지막 세션 상태를 둡니다.
    private var sessionState = SessionState.pending
    /// 인증 없는 공개 조회(공지)의 요청 계층입니다.
    let httpClient: HTTPClient
    /// 기기 귀속 공지 읽음 기록입니다. 로그아웃에도 남아 정리 배열에 넣지 않습니다.
    let noticeReads: NoticeReadRecord
    /// 마이 공지사항 메뉴의 "새 공지" 배지입니다. 메인 셸이 갱신 계기를 줍니다.
    private(set) lazy var noticeUnread = NoticeUnreadChecker(
        api: NoticeAPI(client: httpClient),
        record: noticeReads,
        clock: clock
    )
    /// 알림함 요청은 앱 전체에서 한 줄로 차례대로 보내야 하므로 하나만 둡니다.
    private(set) lazy var inboxAPI = InboxAPI(client: authorizedClient)
    /// 헤더 종의 점과 알림함이 함께 보는 안 읽은 알림 수입니다.
    private(set) lazy var notificationUnread = NotificationUnreadCounter(api: inboxAPI)
    /// 동의 시트의 광고성 알림 답 저장과 재질문입니다. 메인 셸이 차례를 줍니다.
    private(set) lazy var marketingConsent = MarketingConsentFlow(
        api: PushSettingsAPI(client: authorizedClient),
        record: MarketingConsentRecord(defaults: memberDefaults),
        authorizer: SystemNotificationAuthorization(),
        clock: clock,
        onSaveFailed: { [toast] in toast.show($0, length: .short) }
    )
    /// 회원 suite입니다. 회원 귀속 기록(광고 재질문 단계)이 씁니다.
    private let memberDefaults: UserDefaults
    /// 기기 suite입니다. 로그아웃해도 남는 기기 기록(제작 첫 진입 안내)이 씁니다.
    private let deviceDefaults: UserDefaults
    /// 기능 화면의 요청 객체는 화면마다 만들고 이 요청 계층을 함께 씁니다.
    let authorizedClient: AuthorizedHTTPClient
    /// 게스트도 받는 조회와 제출(탐색, 스토리 상세, 피드백)의 요청 계층입니다.
    let optionalAuthClient: OptionalAuthHTTPClient
    /// 제작 데이터베이스입니다. 로그아웃에서 지우지 않고 회원 ID로 격리하므로 정리 배열에 넣지 않습니다.
    let creationRecords: CreationRecordStore
    /// 제작 탭의 기기 진행 카드와 완성 요청입니다. 서버 초안 목록을 회원 ID와 함께 메모리에 두고 로그아웃 정리에서 비웁니다.
    let creationProgress: CreationProgressRepository
    /// 간편 제작 세 단계가 같은 초안 ID로 함께 쓰는 세션입니다.
    let creationSessions = SimpleCreationSessions()
    /// 일반 제작 폼이 검수 결과를 기다리는 제출본입니다. 앞에서 받은 같은 결과의 알림을 숨기는 데도 씁니다.
    let generalReviewWatch: GeneralReviewWatch
    private(set) lazy var studioLists = StudioAPI(client: authorizedClient)
    /// 초대 공유 문구 끝의 웹 주소입니다. 없으면 주소 줄을 빼고 공유합니다.
    let webURL: URL?
    /// `CFBundleShortVersionString`입니다. 마이 하단과 피드백 요청에 싣습니다.
    let appVersion: String?

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard
            let http = HTTPConfiguration(infoDictionary: info),
            let links = LegalDocumentLinks(infoDictionary: info),
            let suites = UserDefaultsSuites()
        else { preconditionFailure("Info.plist의 서버 주소나 법적 문서 주소, 또는 UserDefaults suite 이름이 잘못됐습니다.") }
        (self.links, memberDefaults, deviceDefaults) = (links, suites.member, suites.device)
        webURL = (info["ManyakWebURL"] as? String).flatMap(URL.init(string:))
        appVersion = info["CFBundleShortVersionString"] as? String
        themeModes = ThemeModeStore(defaults: suites.device)
        (recentStorySearches, chatPreferences) = Self.makeDeviceStores(suites.device)
        // 크래시를 받으려면 첫 화면보다 먼저 초기화해야 합니다. 설정 파일이 없는 빌드는 Firebase 기능 없이 실행됩니다.
        let firebase = ManyakFirebase.configure()
        pushTokens = firebase.map { FirebaseMessagingClient($0) } ?? UnavailablePushTokens()
        let analytics = Self.makeAnalytics(info: info, firebase: firebase)
        self.analytics = analytics
        // 카카오 SDK는 첫 화면과 URL 처리보다 먼저 초기화해야 해서 앱 시작에서 만듭니다.
        providers = ProviderSDK(
            configuration: ProviderConfiguration(infoDictionary: info),
            presentingViewController: PresentingViewController.top
        )

        let (clock, deviceIds) = (SystemClock(), DeviceIdStore(fileURL: DeviceIdStore.defaultFileURL))
        self.clock = clock
        let (client, appUpdates) = Self.makeRequests(http, providers, deviceIds, analytics, (suites.device, clock))
        (httpClient, self.appUpdates) = (client, appUpdates)
        (noticeReads, gate) = (NoticeReadRecord(defaults: suites.device), SessionGate(clock: clock))
        let vault = SessionTokenVault()
        let tokens = SessionTokenProvider(gate: gate, vault: vault, client: client, clock: clock)
        let (authorizedClient, optionalAuthClient) = Self.makeTokenClients(client, tokens: tokens, gate: gate)
        (self.authorizedClient, self.optionalAuthClient) = (authorizedClient, optionalAuthClient)
        let inviteOnboarding = InviteOnboardingRepository(suites: suites)
        (self.inviteOnboarding, storyOnboarding) = (inviteOnboarding, StoryOnboardingRepository(suites: suites))
        let appleSignIns = AppleSignInRecord(defaults: suites.member)
        // 신규 가입 안내를 가진 기능은 `signupOnboarding`에 기록 구현을 넣습니다.
        signIn = SocialSignIn(
            gate: gate,
            tokens: tokens,
            client: client,
            identity: providers,
            appleSignIns: appleSignIns,
            signupOnboarding: [inviteOnboarding]
        )
        appleCredentials = AppleCredentialWatch(gate: gate, record: appleSignIns, states: SystemAppleCredentialStates())
        consents = MemberConsentRepository(client: authorizedClient, gate: gate)
        creditPolicy = CreditPolicyRepository(client: client)
        trials = TrialsRepository(client: authorizedClient, gate: gate)
        storyLists = StoryListAPI(client: client, optionalAuthClient: optionalAuthClient)
        creditRefreshLimiter = MemberCreditRefreshLimiter(clock: clock)
        let (memberProfiles, creation) = Self.makeMember(authorizedClient, gate, suites, clock, (trials, analytics))
        (self.memberProfiles, creationRecords, creationProgress) = (memberProfiles, creation.0, creation.1)
        personas = PersonaRepository(client: authorizedClient, gate: gate)
        reportSubmitter = Self.makeReportSubmitter(client: authorizedClient, analytics: analytics, toast: toast)
        generalReviewWatch = GeneralReviewWatch(clock: clock)
        (notificationResponder, foregroundNotifications) = Self.makeNotificationResponder(
            profiles: memberProfiles,
            analytics: analytics,
            entries: entries,
            moderation: generalReviewWatch
        )
        let push = Self.makePush(tokens: pushTokens, client: authorizedClient, gate: gate, clock: clock, suites: suites)
        (pushRegistrar, pushCleanup) = (push.registrar, push.cleanup)
        let termination = Self.makeTermination(
            gate: gate,
            vault: vault,
            client: client,
            providers: providers,
            suites: suites,
            stores: [
                consents, trials, memberProfiles, personas, inviteOnboarding, pushCleanup,
                creationProgress, creationSessions,
            ],
            imageLoader: imageLoader,
            deviceIds: deviceIds,
            analytics: analytics,
            clock: clock,
            pushRegistrar: push.registrar
        )
        self.termination = termination
        // 조립 객체는 프로세스마다 한 번 만들어지고 그때마다 콜드 스타트 스플래시가 덮으므로, 걷힐 때까지 시트를 미룹니다.
        consentStore = ConsentStore(consents: consents, signIn: signIn, gate: gate, holdsSheet: true) {
            await termination.signOut()
        }
        access = Self.makeAccess(consentStore)
        foregroundNotifications.onForegroundArrival = { [weak self] in self?.notificationUnread.refresh() }
    }

    private static func makeAccess(_ consentStore: ConsentStore) -> MemberAccess {
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "debugShell") { return .debugMember }
        #endif
        return MemberAccess { consentStore.state.isSatisfied }
    }

    /// 토큰 저장과 회원 공개가 같은 격리 안이라 세션이 게스트면 저장된 토큰이 없습니다.
    private static func makeTokenClients(
        _ client: HTTPClient,
        tokens: SessionTokenProvider,
        gate: SessionGate
    ) -> (AuthorizedHTTPClient, OptionalAuthHTTPClient) {
        let authorized = AuthorizedHTTPClient(client: client, tokens: tokens)
        let optional = OptionalAuthHTTPClient(client: client, authorized: authorized) {
            if case .guest = await gate.state { true } else { false }
        }
        return (authorized, optional)
    }

    /// 회원 프로필과 제작 기록입니다. 제작 탭 진행 카드는 프로필의 회원 ID로 기록을 거릅니다.
    /// 완성 실행자는 완성을 확정하면 체험 사용량을 다시 읽고 분석을 보냅니다.
    private static func makeMember(
        _ client: AuthorizedHTTPClient,
        _ gate: SessionGate,
        _ suites: UserDefaultsSuites,
        _ clock: SystemClock,
        _ completion: (trials: TrialsRepository, analytics: Analytics)
    ) -> (MemberProfileRepository, (CreationRecordStore, CreationProgressRepository)) {
        let profiles = MemberProfileRepository(client: client, gate: gate, suites: suites, clock: clock)
        let records = CreationRecordStore()
        let progress = CreationProgressRepository(
            records: records,
            client: client,
            trials: completion.trials,
            analytics: completion.analytics,
            clock: clock,
            currentOwnerId: { profiles.profile?.id }
        )
        return (profiles, (records, progress))
    }

    // 조립 인자를 그대로 넘기는 함수라 매개변수가 많습니다.
    // swiftlint:disable:next function_parameter_count
    private static func makeTermination(
        gate: SessionGate,
        vault: SessionTokenVault,
        client: HTTPClient,
        providers: ProviderSDK,
        suites: UserDefaultsSuites,
        stores: [any UserScopedStore],
        imageLoader: ManyakImageLoader,
        deviceIds: DeviceIdStore,
        analytics: Analytics,
        clock: SystemClock,
        pushRegistrar: PushTokenRegistrar
    ) -> SessionTerminationCoordinator {
        SessionTerminationCoordinator(
            gate: gate,
            vault: vault,
            client: client,
            providers: providers,
            suites: suites,
            stores: memberStores(stores, suites: suites, imageLoader: imageLoader),
            deviceIds: deviceIds,
            beginDeviceIdChange: { analytics.beginDeviceIdChange() },
            setDeviceId: { analytics.setDeviceId($0) },
            clock: clock,
            // 세션의 쓰기 차단 전에 이 기기의 FCM 토큰을 서버에서 지웁니다. 장벽 뒤에는 삭제 요청이 쓸 토큰을 다시 받을 수 없습니다.
            prepareUserSignOut: { await pushRegistrar.closeAndDeleteServerToken() }
        )
    }

    /// 로그아웃에도 남는 기기 저장소입니다. 초기화 본문 길이 제한 때문에 묶었습니다.
    private static func makeDeviceStores(_ device: UserDefaults) -> (RecentStorySearches, ChatPreferencesStore) {
        (RecentStorySearches(defaults: device), ChatPreferencesStore(defaults: device))
    }

    /// 현재 회원 공개 식별자는 회원 세션이고 프로필이 도착했을 때만 확인된 것으로 봅니다.
    private static func makeNotificationResponder(
        profiles: MemberProfileRepository,
        analytics: Analytics,
        entries: ExternalEntryInbox,
        moderation: any ModerationResultWatching
    ) -> (NotificationCenterDelegate, ForegroundNotificationContext) {
        let context = ForegroundNotificationContext()
        // 일반 제작 폼이 결과를 기다리거나 막 보여 준 제출본의 검수 알림은 앞에서 숨깁니다.
        context.moderation = moderation
        let responder = NotificationCenterDelegate(
            currentMemberId: { context.isMember ? profiles.profile?.id : nil },
            moderation: { context.moderation },
            analytics: analytics,
            // 알림함 작업이 안 읽은 수 다시 읽기를 여기에 연결합니다.
            onForegroundArrival: { context.onForegroundArrival() },
            onOpen: { entries.receive($0) }
        )
        return (responder, context)
    }

    private static func makePush(
        tokens: any PushTokenProviding,
        client: AuthorizedHTTPClient,
        gate: SessionGate,
        clock: SystemClock,
        suites: UserDefaultsSuites
    ) -> (registrar: PushTokenRegistrar, cleanup: PushNotificationCleanup) {
        let pendingDeletion = DeviceTokenDeletionRecord(defaults: suites.device)
        let registrar = PushTokenRegistrar(
            tokens: tokens,
            api: PushTokenAPI(client: client),
            gate: gate,
            clock: clock,
            pendingDeletion: pendingDeletion
        )
        return (registrar, PushNotificationCleanup(tokens: tokens, clock: clock, pendingDeletion: pendingDeletion))
    }

    private static func makeReportSubmitter(
        client: AuthorizedHTTPClient,
        analytics: Analytics,
        toast: ManyakToastCenter
    ) -> StoryReportSubmitter {
        StoryReportSubmitter(
            reports: StoryReportAPI(client: client),
            analytics: analytics,
            crashes: analytics,
            showToast: { toast.show($0, length: .short) }
        )
    }

    /// 회원 데이터를 가진 저장소의 등록 배열입니다. 빠진 저장소는 로그아웃 뒤 다음 회원에게 이전 회원의 데이터를 남깁니다.
    private static func memberStores(
        _ repositories: [any UserScopedStore],
        suites: UserDefaultsSuites,
        imageLoader: ManyakImageLoader
    ) -> [any UserScopedStore] {
        var stores =
            repositories + [
                MarketingConsentRecord(defaults: suites.member), suites.memberCleanup,
                ImageCacheCleanup(loader: imageLoader),
            ]
        #if DEBUG
            if DebugServer.Scenario.launched == .cleanupError {
                stores.append(DebugServer.FailingCleanup())
            }
        #endif
        return stores
    }

    /// 메인 셸의 권한 단계가 쓰는 권한 포트입니다. 이 단계만 Debug 대역을 쓸 수 있고 알림 설정과 광고 재질문은 늘 시스템 포트입니다.
    private static var launchPermissionAuthorizer: any NotificationAuthorizing {
        #if DEBUG
            if DebugSilentNotificationAuthorization.isLaunched {
                return DebugSilentNotificationAuthorization()
            }
        #endif
        return SystemNotificationAuthorization()
    }

    private static func makeAnalytics(info: [String: Any], firebase: ManyakFirebase?) -> Analytics {
        #if DEBUG
            let isDebugBuild = true
        #else
            let isDebugBuild = false
        #endif
        return Analytics(
            configuration: AnalyticsConfiguration(infoDictionary: info, isDebugBuild: isDebugBuild),
            makeAmplitude: { apiKey, deviceId, userId in
                AmplitudeSDKClient(apiKey: apiKey, deviceId: deviceId, userId: userId)
            },
            crashlytics: firebase.map {
                FirebaseCrashlyticsClient($0, collectsReports: !isDebugBuild)
            }
        )
    }

    private static func makeSessionConfiguration(providers: ProviderSDK) -> URLSessionConfiguration {
        let configuration = HTTPConfiguration.makeSessionConfiguration()
        #if DEBUG
            if let scenario = DebugServer.Scenario.launched {
                DebugServer.install(scenario, in: configuration)
                providers.debugIdToken = DebugServer.idToken
            } else if DebugRequestOverride.isLaunched {
                DebugRequestOverride.install(in: configuration)
            }
        #endif
        return configuration
    }

    /// 종료 정리는 장벽을 닫기 전에 세션을 `pending`으로 공개합니다. 그때 진행 중인 신고와 토큰 등록을 멈춰야
    /// 장벽 뒤 토큰 정리 때문에 돌아온 실패가 로그아웃 화면 위에 안내와 실패 이벤트로 나가지 않고 다음 회원으로 넘어가지 않습니다.
    private func observeSession() async {
        for await state in await gate.states() {
            sessionState = state
            foregroundNotifications.isMember = state == .member
            switch state {
            case .pending:
                reportSubmitter.cancelAll()
                authorBlockRequests.cancelAll()
                notificationUnread.reset()
                marketingConsent.reset()
                pushRegistrar.close()
            case .guest:
                // 기다리면 그사이 로그인한 회원의 상태 변화를 처리하지 못하므로 따로 돌립니다.
                Task { await pushCleanup.retryPendingDeletion() }
                pruneDeliveredNotifications()
            case .cleanupFailed:
                pruneDeliveredNotifications()
            case .member:
                pruneDeliveredNotifications()
            }
        }
    }

    /// 앱이 다시 앞으로 왔습니다. 실패한 토큰 등록과 지우지 못한 기기 토큰을 다시 시도하고,
    /// 회원이면 떠나 있는 동안 끊긴 완성 요청의 결과를 확인합니다.
    func appBecameActive() {
        // 스토어에서 돌아왔을 때도 여기서 다시 읽어 버전이 충족되면 필수 업데이트 화면을 걷습니다.
        // 시작 판정 전(콜드 스타트의 첫 활성)에는 기기 ID를 읽기 전이라 `run()`이 판정 뒤에 읽습니다.
        if sessionState != .pending {
            Task { [appUpdates] in await appUpdates.check() }
        }
        pushRegistrar.retry()
        resendUnfinishedPurchases()
        Task { [appleCredentials] in await appleCredentials.check() }
        refreshCompletionRequests()
        // 시작 판정 전(pending)에는 복원 중인 회원의 토큰일 수 있어 판정된 게스트일 때만 지웁니다.
        if case .guest = sessionState {
            Task { await pushCleanup.retryPendingDeletion() }
        }
        pruneDeliveredNotifications()
    }

    /// 알림 센터에 남은 다른 회원의 알림을 지웁니다. 회원 세션이 아니면 모두 지우고, 회원이지만 프로필이 아직 없으면
    /// 프로필이 도착할 때(`observeMemberId`) 지웁니다. 시작 판정 전에는 지우지 않습니다.
    private func pruneDeliveredNotifications() {
        let keeping: String?
        switch sessionState {
        case .pending: return
        case .guest, .cleanupFailed: keeping = nil
        case .member:
            guard let memberId = memberProfiles.profile?.id else { return }
            keeping = memberId
        }
        Task { await deliveredNotifications.prune(keepingRecipient: keeping) }
    }

    /// 회원 프로필이 도착하거나 바뀌면 남은 알림을 다시 정리합니다. 셸 밖(동의 시트)에 있는 회원도 포함합니다.
    private func observeMemberId() async {
        let profiles = memberProfiles
        for await memberId in Observations({ profiles.profile?.id }) where memberId != nil {
            pruneDeliveredNotifications()
            creationProgress.memberChanged()
            // 앱 시작과 로그인 회원 변경 때 그 회원이 결제하고 적립받지 못한 거래를 다시 보냅니다.
            resendUnfinishedPurchases()
            // 다음 실행에서 남은 완성 요청은 회원 ID가 준비된 뒤에 확인합니다.
            refreshCompletionRequests()
        }
    }

    /// 완성 중인 요청의 결과를 확인합니다. 회원 세션이 아니거나(종료 정리 중 포함) 회원 ID가 아직 없으면 하지 않습니다.
    private func refreshCompletionRequests() {
        guard case .member = sessionState else { return }
        Task { await creationProgress.refreshCompletionRequests() }
    }

    /// 서버가 회원 탈퇴를 확인한 뒤 탈퇴 화면이 부릅니다. 정리는 화면보다 오래 살아야 하므로 앱 수명 작업에서 돌립니다.
    /// 서버가 탈퇴 처리에서 회원의 토큰을 모두 지우므로 로그아웃과 달리 서버 토큰 삭제를 시도하지 않습니다.
    func finishWithdrawal() {
        let memberId = memberProfiles.profile?.id
        Task {
            // 세션 종료 전에 그 회원의 제작 데이터베이스 행을 한 번 지웁니다.
            // 실패해도 종료는 막지 않습니다. 남은 행은 소유 회원 ID로 격리돼 다른 회원에게 보이지 않습니다.
            if let memberId {
                _ = await creationRecords.removeCreationData(ownerId: memberId)
            }
            await termination.signOutAfterWithdrawal()
        }
    }

    /// 앱 수명 동안 한 번 부릅니다. 세션을 판정한 뒤 종료 요청을 계속 받고 그와 함께 정책을 한 번 읽습니다.
    func run() async {
        await termination.start(whenProtectedDataAvailable: { await ProtectedData.available() })
        await withDiscardingTaskGroup { group in
            group.addTask { await self.termination.observeTerminationRequests() }
            group.addTask { [appleCredentials] in await appleCredentials.run() }
            group.addTask { await self.observeSession() }
            group.addTask { await self.pushRegistrar.observeTokenUpdates() }
            group.addTask { await self.observeMemberId() }
            // 거래 갱신은 실행 직후부터 받아야 승인 대기 뒤 승인된 거래를 놓치지 않습니다.
            group.addTask { await self.creditPurchases.observeTransactionUpdates() }
            // 정책은 인증 없는 공개 조회라 세션과 관계없이 읽습니다. 실패하면 로그인 화면이 자리표시 수치를 둡니다.
            // 기기 ID를 읽은 뒤에 보내야 요청이 기기 ID 없이 막히지 않습니다.
            group.addTask { _ = try? await self.creditPolicy.refresh() }
            // 업데이트 정책도 같은 이유로 여기서 읽습니다. 결과를 기다리는 화면은 없어 시작을 늦추지 않습니다.
            group.addTask { await self.appUpdates.check() }
            group.addTask { await self.appUpdates.observeUpdateRequired() }
            #if DEBUG
                group.addTask { await DebugAutopilot.run(self) }
            #endif
        }
    }
}

extension AppServices {
    /// 무인증 요청 계층과 업데이트 판정입니다. 요청 계층의 426 통로를 먼저 열고 판정은 그 요청 계층으로 정책을 읽습니다.
    fileprivate static func makeRequests(
        _ http: HTTPConfiguration,
        _ providers: ProviderSDK,
        _ deviceIds: DeviceIdStore,
        _ analytics: Analytics,
        _ updates: (deviceDefaults: UserDefaults, clock: SystemClock)
    ) -> (HTTPClient, AppUpdateGate) {
        let (updateRequired, updateRequiredSink) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let client = HTTPClient(
            configuration: http,
            session: URLSession(configuration: makeSessionConfiguration(providers: providers)),
            deviceIds: deviceIds,
            sessionIds: analytics,
            onUpdateRequired: { updateRequiredSink.yield() }
        )
        let appUpdates = AppUpdateGate(
            currentVersion: http.appVersion,
            policies: AppVersionPolicyAPI(client: client),
            dismissals: AppUpdateDismissalRecord(defaults: updates.deviceDefaults),
            clock: updates.clock,
            updateRequired: updateRequired
        )
        return (client, appUpdates)
    }

    fileprivate func makeCreditPurchases() -> CreditPurchases {
        CreditPurchases(
            billing: StoreKitBilling(),
            products: CreditProductAPI(client: httpClient),
            crediting: AppStorePurchaseAPI(client: authorizedClient),
            members: memberProfiles,
            // 결제의 appAccountToken이자 재전송할 거래를 고르는 기준인 회원 공개 식별자입니다.
            accountToken: { [memberProfiles] in memberProfiles.profile.flatMap { UUID(uuidString: $0.id) } },
            analytics: analytics,
            clock: clock,
            announce: { [toast] in toast.show($0.message, length: $0.toastLength) }
        )
    }

    /// 회원 식별자를 아직 받지 못했으면 아무것도 보내지 않고, 식별자가 도착할 때 다시 부릅니다.
    fileprivate func resendUnfinishedPurchases() {
        guard case .member = sessionState else { return }
        Task { await creditPurchases.resendUnfinished() }
    }
}

/// 이미지 캐시는 회원이 본 이미지를 담고 있어 로그아웃 정리에서 비웁니다.
/// 디자인 시스템은 정리 계약을 모르므로 앱이 감싸 등록합니다.
private struct ImageCacheCleanup: UserScopedStore {
    let loader: ManyakImageLoader

    var storeName: String {
        "image_cache"
    }

    func clearUserData() async -> Bool {
        await loader.removeAllCachedImages()
        return true
    }
}

/// 앱이 앞에 있을 때 알림 표시 판단이 동기로 읽는 값입니다.
@MainActor
final class ForegroundNotificationContext {
    /// 마지막으로 공개된 세션이 회원인지입니다.
    var isMember = false
    var moderation: any ModerationResultWatching = NoModerationResultWatch()
    /// 현재 회원의 알림이 앞에서 도착했습니다. 안 읽은 알림 수를 다시 읽습니다.
    var onForegroundArrival: () -> Void = {}
}
