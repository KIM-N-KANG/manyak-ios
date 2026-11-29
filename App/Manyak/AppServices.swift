import Foundation
import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import ManyakCredit
import ManyakDesignSystem
import ManyakHome
import ManyakLegal
import ManyakMy
import ManyakNetwork

/// 앱 수명 객체를 한 번만 만들어 생성자로 넘기는 조립 객체입니다.
///
/// 인증 요청 계층, 토큰 포트와 재발급의 순환은 재발급을 무인증 요청 계층으로 보내고 여기서 만드는 순서로 끊습니다.
@MainActor
final class AppServices {
    let analytics: Analytics
    let providers: ProviderSDK
    let imageLoader = ManyakImageLoader()
    let gate: SessionGate
    let signIn: SocialSignIn
    let consents: MemberConsentRepository
    let consentStore: ConsentStore
    let creditPolicy: CreditPolicyRepository
    /// 체험 잔여를 보이는 화면은 이 인스턴스를 받아야 로그아웃 정리가 같은 값을 비웁니다.
    let trials: TrialsRepository
    let termination: SessionTerminationCoordinator
    let links: LegalDocumentLinks
    /// 기기 귀속 값이라 로그아웃 정리에 넣지 않습니다. 마이의 테마 변경도 이 인스턴스를 받습니다.
    let themeModes: ThemeModeStore
    /// 회원 정보의 기준 저장소입니다. 외부 진입은 이 프로필이 도착한 뒤 소비하고 푸시 수신자를 이 회원과 비교합니다.
    let memberProfiles: MemberProfileRepository
    /// 앱 열기 링크와 푸시 탭의 보류 칸입니다. 로그인 전에 받은 진입도 여기서 기다립니다.
    let entries = ExternalEntryInbox()
    /// 알림 센터는 위임 객체를 약하게 잡으므로 앱 수명 동안 여기서 잡아 둡니다.
    let notificationEntries: NotificationEntryReceiver
    let clock: SystemClock
    /// 홈, 탐색과 검색의 공개 스토리 목록 요청입니다.
    let storyLists: StoryListAPI

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard
            let http = HTTPConfiguration(infoDictionary: info),
            let links = LegalDocumentLinks(infoDictionary: info),
            let suites = UserDefaultsSuites()
        else { preconditionFailure("Info.plist의 서버 주소나 법적 문서 주소, 또는 UserDefaults suite 이름이 잘못됐습니다.") }
        self.links = links
        themeModes = ThemeModeStore(defaults: suites.device)
        let analytics = Self.makeAnalytics(info: info)
        self.analytics = analytics
        // 카카오 SDK는 첫 화면과 URL 처리보다 먼저 초기화해야 해서 앱 시작에서 만듭니다.
        providers = ProviderSDK(
            configuration: ProviderConfiguration(infoDictionary: info),
            presentingViewController: PresentingViewController.top
        )

        let clock = SystemClock()
        self.clock = clock
        let deviceIds = DeviceIdStore(fileURL: DeviceIdStore.defaultFileURL)
        let client = HTTPClient(
            configuration: http,
            session: URLSession(configuration: Self.makeSessionConfiguration(providers: providers)),
            deviceIds: deviceIds,
            sessionIds: analytics
        )
        gate = SessionGate(clock: clock)
        let vault = SessionTokenVault()
        let tokens = SessionTokenProvider(gate: gate, vault: vault, client: client, clock: clock)
        let authorizedClient = AuthorizedHTTPClient(client: client, tokens: tokens)
        // 신규 가입 안내를 가진 기능은 `signupOnboarding`에 기록 구현을 넣습니다.
        signIn = SocialSignIn(gate: gate, tokens: tokens, client: client, identity: providers, signupOnboarding: [])
        consents = MemberConsentRepository(client: authorizedClient, gate: gate)
        creditPolicy = CreditPolicyRepository(client: client)
        trials = TrialsRepository(client: authorizedClient, gate: gate)
        storyLists = StoryListAPI(client: authorizedClient)
        memberProfiles = MemberProfileRepository(client: authorizedClient, gate: gate, suites: suites, clock: clock)
        notificationEntries = NotificationEntryReceiver(inbox: entries)
        let termination = SessionTerminationCoordinator(
            gate: gate,
            vault: vault,
            client: client,
            providers: providers,
            suites: suites,
            stores: Self.memberStores(
                consents: consents,
                trials: trials,
                memberProfiles: memberProfiles,
                suites: suites,
                imageLoader: imageLoader
            ),
            deviceIds: deviceIds,
            beginDeviceIdChange: { analytics.beginDeviceIdChange() },
            setDeviceId: { analytics.setDeviceId($0) },
            clock: clock
        )
        self.termination = termination
        consentStore = ConsentStore(
            consents: consents,
            signIn: signIn,
            gate: gate,
            signOut: { await termination.signOut() }
        )
    }

    /// 회원 데이터를 가진 저장소의 등록 배열입니다. 빠진 저장소는 로그아웃 뒤 다음 회원에게 이전 회원의 데이터를 남깁니다.
    private static func memberStores(
        consents: MemberConsentRepository,
        trials: TrialsRepository,
        memberProfiles: MemberProfileRepository,
        suites: UserDefaultsSuites,
        imageLoader: ManyakImageLoader
    ) -> [any UserScopedStore] {
        var stores: [any UserScopedStore] = [
            consents,
            trials,
            memberProfiles,
            suites.memberCleanup,
            ImageCacheCleanup(loader: imageLoader),
        ]
        #if DEBUG
            if DebugServer.Scenario.launched == .cleanupError {
                stores.append(DebugServer.FailingCleanup())
            }
        #endif
        return stores
    }

    /// 크래시를 받으려면 첫 화면보다 먼저 초기화해야 합니다. 설정 파일이 없는 빌드는 크래시 리포트 없이 실행됩니다.
    private static func makeAnalytics(info: [String: Any]) -> Analytics {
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
            crashlytics: ManyakFirebase.configure().map {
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
            }
        #endif
        return configuration
    }

    /// 서버가 회원 탈퇴를 확인한 뒤 탈퇴 화면이 부릅니다. 정리는 화면보다 오래 살아야 하므로 앱 수명 작업에서 돌립니다.
    func finishWithdrawal() {
        Task {
            // 그 회원의 제작 데이터베이스 행 삭제는 제작 저장소가 생기면 여기서 세션 종료 전에 한 번 시도합니다.
            // 실패해도 종료는 막지 않습니다. 남은 행은 소유 회원 ID로 격리돼 다른 회원에게 보이지 않습니다.
            await termination.signOut()
        }
    }

    /// 앱 수명 동안 한 번 부릅니다. 세션을 판정한 뒤 종료 요청을 계속 받고 그와 함께 정책을 한 번 읽습니다.
    func run() async {
        await termination.start(whenProtectedDataAvailable: { await ProtectedData.available() })
        await withDiscardingTaskGroup { group in
            group.addTask { await self.termination.observeTerminationRequests() }
            // 정책은 인증 없는 공개 조회라 세션과 관계없이 읽습니다. 실패하면 로그인 화면이 자리표시 수치를 둡니다.
            // 기기 ID를 읽은 뒤에 보내야 요청이 기기 ID 없이 막히지 않습니다.
            group.addTask { _ = try? await self.creditPolicy.refresh() }
            #if DEBUG
                group.addTask { await DebugAutopilot.run(self) }
            #endif
        }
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
