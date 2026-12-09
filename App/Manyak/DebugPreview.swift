#if DEBUG
    import ManyakAnalytics
    import ManyakChat
    import ManyakCommon
    import ManyakCreate
    import ManyakCredit
    import ManyakDesignSystem
    import ManyakHome
    import ManyakLegal
    import ManyakLogin
    import ManyakMy
    import ManyakNotice
    import ManyakNotification
    import ManyakOnboarding
    import ManyakReport
    import ManyakStory
    import ManyakStudio
    import SwiftUI
    import Synchronization

    /// 앱 셸과 라우터가 붙기 전의 화면을 실제 앱 창에서 바로 띄우는 Debug 전용 진입입니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 실행 인자 `-debugPreview <이름>`으로 고르면 로그인과 시작 판정 없이 그 확인 화면을 루트에 둡니다.
    /// 화면마다의 상태는 각 확인 화면의 실행 인자(`-myScenario`, `-personaScenario` 등)로 고릅니다.
    enum DebugPreview: String {
        case my
        case profileEdit
        case persona
        case invite
        case withdrawal
        case feedback
        case licenses
        case imageViewer
        case components
        case toast
        case storyReport
        case sheets
        case login
        case consent
        case chatRoom
        case chatList
        case storyline
        case additionalInfo
        case explore
        case storyDetail
        case storyChat
        case inbox
        case studio
        case keyword
        case general
        case createMethod
        case creditCharge
        case home
        case onboarding
        case notices
        case notificationSettings
        case splash
        case appUpdate

        static var launched: DebugPreview? {
            UserDefaults.standard.string(forKey: "debugPreview").flatMap(DebugPreview.init(rawValue:))
        }

        @ViewBuilder
        var screen: some View {
            switch self {
            case .my: MyScreenPreview()
            case .profileEdit: ProfileEditPreview()
            case .persona: PersonaPreview()
            case .invite: InvitePreview()
            case .withdrawal: WithdrawalPreview()
            case .feedback: FeedbackPreview()
            case .licenses: OpenSourceLicensesPreview()
            case .imageViewer: ImageViewerThemePreview()
            case .components: ManyakComponentPreview()
            case .toast: ToastPreview()
            case .storyReport: StoryReportSheetPreview()
            case .sheets: SheetsPreview()
            // `-loginSignsIn apple`처럼 제공자를 주면 그 버튼의 진행 표시를 1분 동안 둡니다.
            case .login:
                if let provider = UserDefaults.standard.string(forKey: "loginSignsIn").flatMap(
                    AuthProvider.init(rawValue:)
                ) {
                    LoginScreenDemo(delay: .seconds(60), signsInWith: provider)
                } else {
                    LoginScreenDemo()
                }
            // 동의 상태는 `-consentScenario`로 고릅니다.
            case .consent:
                ConsentSheetDemo { isUnderSheet in
                    // 콜드 스타트는 저장 세션이라 앱처럼 시작 화면 위에 시트를 띄웁니다.
                    if UserDefaults.standard.string(forKey: "consentScenario") == "coldStart" {
                        StartupScreen(showsConsentFailure: false) { EmptyView() }
                    } else {
                        LoginScreenDemo(notice: nil, isUnderSheet: isUnderSheet)
                    }
                } splash: { isReady, onFinished in
                    LaunchSplash(isReady: isReady) { onFinished() }
                }
            case .chatRoom: ChatRoomPreview()
            // 상태는 `-chatListScenario`로 고릅니다. 탭 루트 헤더와 종 버튼은 앱 셸처럼 붙입니다.
            case .chatList: ChatListTabPreview()
            // 상태는 `-storylineScenario`로 고릅니다.
            case .storyline: StorylinePreview()
            // 상태는 `-additionalInfoScenario`로 고릅니다.
            case .additionalInfo: AdditionalInfoPreview()
            case .explore: ExplorePreview()
            // 표지, 소유, 좋아요, 인물 수는 `-storyPreviewCover`, `-storyPreviewOwner`, `-storyPreviewLiked`, `-storyPreviewCharacters`로 고릅니다.
            case .storyDetail: StoryDetailPreviewScreen()
            // 상세의 시작 시트에서 채팅을 시작해 같은 스택에 채팅방을 쌓습니다. `-storyDetailOpenStartSheet closed`와
            // `-storyDetailStartChat YES`로 시트를 열고 시작을 누릅니다.
            case .storyChat: StoryDetailPreviewScreen { _ in ChatRoomPreview(embedsNavigationStack: false) }
            case .inbox: InboxPreview()
            // 상태는 `-studioScenario`로 고릅니다. 탭 루트 헤더와 종 버튼은 앱 셸처럼 붙입니다.
            case .studio: StudioTabPreview()
            // 상태는 `-keywordScenario`로 고릅니다.
            case .keyword: KeywordPreview()
            // 상태는 `-generalScenario`로 고릅니다.
            case .general: GeneralCreatePreview()
            // 제작 방식 선택의 움직이는 장면을 봅니다. 고르면 아무 데도 가지 않습니다.
            case .createMethod:
                NavigationStack {
                    CreateMethodScreen(analytics: PreviewAnalytics(), onSelectSimple: {}, onSelectGeneral: {})
                }
            // 상태는 `-creditChargeScenario`로 고릅니다.
            case .creditCharge: CreditChargePreview()
            // 아래 넷은 응답을 `-previewLoadDelay`만큼 늦춰 로딩 골격과 내용으로 바뀌는 순간을 봅니다.
            case .home: HomePreview()
            case .onboarding: OnboardingPreview()
            // `-noticePreviewDetail YES`면 상세를 엽니다.
            case .notices: NoticePreview()
            // `-notificationSettingsMarketing YES`면 광고 알림이 켜져 있습니다.
            case .notificationSettings: NotificationSettingsPreview()
            case .splash: SplashPreview()
            // 상태는 `-appUpdateScenario`로 고릅니다.
            case .appUpdate: AppUpdatePreview()
            }
        }
    }

    /// 스플래시를 로그인 화면 위에서 되풀이합니다. 앱이 뜨는 부하가 지난 뒤의 움직임을 녹화로 확인할 때 씁니다.
    /// `-splashHoldMillis 1500`이면 다 그린 뒤 그만큼 더 기다렸다 넘어가 준비가 늦을 때의 모습을 봅니다.
    private struct SplashPreview: View {
        @State private var round = 0
        @State private var isReady = false

        var body: some View {
            ZStack {
                LoginScreenDemo()
                LaunchSplash(isReady: isReady) {
                    Task {
                        try? await Task.sleep(for: .seconds(1))
                        isReady = false
                        round += 1
                    }
                }
                .id(round)
            }
            .task(id: round) {
                try? await Task.sleep(for: .milliseconds(UserDefaults.standard.integer(forKey: "splashHoldMillis")))
                isReady = true
            }
        }
    }

    /// 채팅 탭 루트를 앱 셸과 같은 헤더로 그립니다. 목록은 서버 대신 확인용 Store가 줍니다.
    /// `-chatListPushRoom YES`면 3초 뒤 확인용 채팅방을 쌓아 들어가는 전환을 녹화할 수 있습니다.
    private struct ChatListTabPreview: View {
        @State private var store = ChatListPreview.makeStore()
        @State private var opensRoom = false

        var body: some View {
            NavigationStack {
                ChatListScreen(store: store, onOpenChat: { _ in opensRoom = true })
                    .tabRootHeader(.chat)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            NotificationBellButton(hasUnread: false) {}
                        }
                    }
                    .navigationDestination(isPresented: $opensRoom) {
                        ChatRoomPreview(embedsNavigationStack: false)
                    }
            }
            .task {
                guard UserDefaults.standard.bool(forKey: "chatListPushRoom") else { return }
                try? await Task.sleep(for: .seconds(3))
                opensRoom = true
            }
        }
    }

    /// 제작 탭 루트를 앱 셸과 같은 헤더로 그립니다. 목록은 서버 대신 확인용 Store가 줍니다.
    private struct StudioTabPreview: View {
        @State private var store = StudioPreview.makeStore()

        var body: some View {
            NavigationStack {
                StudioScreen(
                    store: store,
                    refreshToken: 0,
                    onCreate: {},
                    onResume: { _ in },
                    onOpenStory: { _ in },
                    onOpenSubmission: { _ in },
                    onEditStory: { _ in },
                    onOpenHome: {}
                )
                .tabRootHeader(.studio)
                .manyakTabRootTrailingBar(
                    isSelected: true,
                    accessory: store.showsCreateButton ? true : nil,
                    carried: nil
                ) { _ in
                    StudioCreateButton { store.send(.createTapped) }
                } trailing: {
                    NotificationBellButton(hasUnread: false) {}
                }
            }
        }
    }

    /// 탐색 탭 루트를 서버 없이 띄웁니다. 표지는 dev 공개 응답의 주소라 막대 뒤 가장자리 효과를 볼 수 있습니다.
    /// `-storyDetailScrollTo`처럼 스크롤 위치를 주는 인자는 없어 시뮬레이터에서 밀어 확인합니다.
    /// 목록은 `-previewLoadDelay`만큼 늦게 받습니다.
    private struct ExplorePreview: View {
        var body: some View {
            NavigationStack {
                ExploreScreen(
                    store: ExploreStore(
                        pages: PreviewExplorePages(),
                        analytics: PreviewAnalytics(),
                        clock: SystemClock()
                    ),
                    entry: 0,
                    onOpenStory: { _ in }
                )
                .tabRootHeader(.explore)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        ExploreSearchButton {}
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        NotificationBellButton(hasUnread: false) {}
                    }
                }
            }
        }

        private struct PreviewExplorePages: ExploreStoryPages {
            private static let covers = [
                "cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83",
                "4c6243da-ddca-418a-8fbb-b62b175175c7_19cb9321",
                "4e1e035f-169f-5f44-87eb-87c614bf5978_12c25008",
                "82993e49-ba7d-5d64-9369-3318b5f6f0ba_99e3928e",
                "e26a83c8-a920-5e6d-bd24-63543b0082d6_a893917f",
            ]

            func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
                try await debugPreviewLoadDelay()
                let items = (0..<12).map { index in
                    StorySummary(
                        id: "preview-\(index)",
                        title: "미리보기 스토리 \(index + 1)",
                        oneLineIntro: "한 줄 소개가 두 줄까지 이어지는 미리보기 스토리입니다",
                        genres: ["판타지", "로맨스"],
                        thumbnailURL: "https://dev-cdn.manyak.app/thumbnails/originals/"
                            + Self.covers[index % Self.covers.count] + ".webp",
                        isOriginal: index == 0,
                        turnCount: index * 10,
                        likeCount: 0,
                        authorNickname: nil
                    )
                }
                return .success(StoryPage(items: items, nextCursor: nil))
            }
        }
    }

    /// 홈 탭 루트를 서버 없이 띄웁니다. 섹션 둘에 표지가 있는 카드를 다섯 장씩 둡니다.
    ///
    /// 실행 인자 `-homeScenario empty`는 빈 목록, `failed`는 조회 실패, `refreshFailed`는 새로고침에만 실패를 돌려줍니다.
    private struct HomePreview: View {
        var body: some View {
            NavigationStack {
                HomeScreen(
                    store: HomeStore(sections: PreviewSections(), analytics: PreviewAnalytics(), clock: SystemClock()),
                    onOpenStory: { _ in },
                    footer: { ManyakBusinessInfoFooter(onOpenTerms: {}, onOpenPrivacy: {}) }
                )
                .tabRootHeader(.home)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NotificationBellButton(hasUnread: false) {}
                    }
                }
            }
        }

        private struct PreviewSections: HomeSectionsSource {
            private static let hasLoaded = Atomic(false)

            func homeSections() async throws(CancellationError) -> DomainResult<[HomeSection]> {
                try await debugPreviewLoadDelay()
                let isRefresh = Self.hasLoaded.exchange(true, ordering: .relaxed)
                switch UserDefaults.standard.string(forKey: "homeScenario") {
                case "empty": return .success([])
                case "failed": return .failure(.network)
                case "refreshFailed" where isRefresh: return .failure(.network)
                default: break
                }
                let sections = ["지금 인기 있는 스토리", "새로 올라온 스토리"].enumerated().map { position, name in
                    HomeSection(
                        serverId: "preview-\(position)",
                        name: name,
                        stories: PreviewStories.items(prefix: "home-\(position)", count: 5),
                        position: position
                    )
                }
                return .success(sections)
            }
        }
    }

    /// 가입 온보딩을 서버 없이 띄웁니다. 오리지널 스토리 다섯 편을 돌려 보고 채팅 시작은 끝나지 않습니다.
    private struct OnboardingPreview: View {
        var body: some View {
            NavigationStack {
                StoryOnboardingScreen(
                    store: StoryOnboardingStore(
                        stories: PreviewOriginals(),
                        chats: PreviewChats(),
                        analytics: PreviewAnalytics(),
                        clock: SystemClock()
                    ),
                    onOpenStory: { _ in },
                    onChatStarted: { _, _ in },
                    onCreate: {}
                )
            }
        }

        private struct PreviewOriginals: PopularOriginalStories {
            func popularOriginals() async throws(CancellationError) -> DomainResult<[StorySummary]> {
                try await debugPreviewLoadDelay()
                return .success(PreviewStories.items(prefix: "onboarding", count: 5))
            }
        }

        private struct PreviewChats: ChatStarter {
            func startChat(
                storyId: String,
                startSettingId: String?,
                personaId: String?
            ) async throws(CancellationError) -> DomainResult<String> {
                do {
                    try await Task.sleep(for: .seconds(86_400))
                } catch {
                    throw CancellationError()
                }
                return .failure(.network)
            }
        }
    }

    /// 홈과 온보딩 확인 화면이 함께 쓰는 dev 공개 표지의 스토리입니다.
    private enum PreviewStories {
        private static let covers = [
            "cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83",
            "4c6243da-ddca-418a-8fbb-b62b175175c7_19cb9321",
            "4e1e035f-169f-5f44-87eb-87c614bf5978_12c25008",
            "82993e49-ba7d-5d64-9369-3318b5f6f0ba_99e3928e",
            "e26a83c8-a920-5e6d-bd24-63543b0082d6_a893917f",
        ]

        static func items(prefix: String, count: Int) -> [StorySummary] {
            (0..<count).map { index in
                StorySummary(
                    id: "\(prefix)-\(index)",
                    title: "미리보기 스토리 \(index + 1)",
                    oneLineIntro: "한 줄 소개가 두 줄까지 이어지는 미리보기 스토리입니다",
                    genres: ["판타지", "로맨스"],
                    thumbnailURL: "https://dev-cdn.manyak.app/thumbnails/originals/" + covers[index % covers.count]
                        + ".webp",
                    isOriginal: index == 0,
                    turnCount: index * 10,
                    likeCount: 0,
                    authorNickname: nil
                )
            }
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    /// 이미지 뷰어를 열었다 닫은 뒤에도 앱의 테마 선택이 남는지 보는 화면입니다. 누르기 도구 없이 확인하도록
    /// 4초 뒤 뷰어를 열고 6초 뒤 닫습니다. `-debugSteps themeLight`와 기기 다크 모드를 함께 씁니다.
    private struct ImageViewerThemePreview: View {
        @Environment(\.manyakTheme) private var theme
        @State private var url: URL?

        var body: some View {
            Text(verbatim: "Theme check")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.colors.surface)
                .foregroundStyle(theme.colors.text)
                .manyakImageViewer(url: url) { url = nil }
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    url = URL(string: "https://dev-cdn.manyak.app/characters/originals/preview.webp")
                    try? await Task.sleep(for: .seconds(2))
                    url = nil
                }
        }
    }

    /// 공용 시트와 알림창을 누르기 없이 캡처하는 화면입니다. 열자마자 `-sheetScenario`로 고른 것을 띄웁니다.
    /// `credit`은 이프 부족 시트(출석 포함), `creditBusy`는 충전 준비 중, `consent`는 광고성 알림 재질문,
    /// `deleteAlert`와 `confirmAlert`는 파괴 확인과 일반 확인 알림창입니다. `options`는 옵션 시트, `confirm`은 확인 버튼이
    /// 있는 시트이고 제목 길이는 `-sheetTitle long|short`, 부제목은 `-sheetSubtitle YES`로 고릅니다.
    private struct SheetsPreview: View {
        private enum Scenario: String {
            case credit, creditBusy, consent, deleteAlert, confirmAlert, options, confirm
        }

        private static let sheetTitle =
            UserDefaults.standard.string(forKey: "sheetTitle") == "long"
            ? "아! 제육이 사라지던 그날의 기합찬 추억이여! 다시 돌아온 취사병의 하루" : "노선도에 없는 역"
        private static let sheetSubtitle = UserDefaults.standard.bool(forKey: "sheetSubtitle") ? "스토리" : nil

        @Environment(\.manyakTheme) private var theme
        @State private var credit = ManyakCreditShortageSheetModel(
            isPresented: false,
            showsAttendance: true,
            isClaimingAttendance: false,
            isCharging: false
        )
        @State private var isAsking = false
        @State private var isDeleteAlertPresented = false
        @State private var isConfirmAlertPresented = false
        @State private var isOptionsPresented = false
        @State private var isConfirmSheetPresented = false

        private let scenario =
            UserDefaults.standard.string(forKey: "sheetScenario").flatMap(Scenario.init(rawValue:)) ?? .credit

        var body: some View {
            Text(verbatim: "Sheets")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.colors.surface)
                .foregroundStyle(theme.colors.text)
                .manyakCreditShortageSheet(
                    credit,
                    onCharge: { credit.isCharging = true },
                    onClaimAttendance: { credit.isClaimingAttendance = true },
                    onClose: { credit.isPresented = false }
                )
                .marketingConsentAlert(
                    isAsking: isAsking,
                    attempt: 1,
                    onAccept: { isAsking = false },
                    onDecline: { isAsking = false }
                )
                // 캡처할 때의 실제 문구로 파괴 확인(스토리 삭제)과 일반 확인(계정 연동)을 띄웁니다.
                .manyakConfirmationAlert(
                    "스토리를 삭제할까요?",
                    isPresented: $isDeleteAlertPresented,
                    message: "삭제하면 목록에서 사라지며 되돌릴 수 없어요",
                    confirmLabel: "삭제하기",
                    isDestructive: true
                ) {}
                .manyakConfirmationAlert(
                    "Google 계정을 연동할까요?",
                    isPresented: $isConfirmAlertPresented,
                    message: "한 번 연동하면 해제할 수 없어요",
                    confirmLabel: "연동하기"
                ) {}
                .manyakOptionsSheet(
                    isPresented: $isOptionsPresented,
                    kind: Self.sheetSubtitle,
                    title: Self.sheetTitle,
                    options: [ManyakOption(0, label: "신고하기", icon: .alertTriangle, group: .manage)]
                ) { _ in }
                .sheet(isPresented: $isConfirmSheetPresented) {
                    Text(verbatim: "본문")
                        .foregroundStyle(theme.colors.text)
                        .manyakSheetContent(
                            title: Self.sheetTitle,
                            subtitle: Self.sheetSubtitle,
                            confirmation: ManyakSheetConfirmation("추가하기") { isConfirmSheetPresented = false }
                        ) { isConfirmSheetPresented = false }
                }
                .task {
                    try? await Task.sleep(for: .seconds(1))
                    switch scenario {
                    case .credit: credit.isPresented = true
                    case .creditBusy:
                        credit.isCharging = true
                        credit.isPresented = true
                    case .consent: isAsking = true
                    case .deleteAlert: isDeleteAlertPresented = true
                    case .confirmAlert: isConfirmAlertPresented = true
                    case .options: isOptionsPresented = true
                    case .confirm: isConfirmSheetPresented = true
                    }
                }
        }
    }

    /// 토스트 모양을 바탕마다 캡처하는 화면입니다. 누르기 도구 없이 확인하도록 열자마자 토스트를 사라지지 않게 띄웁니다.
    /// `-toastScenario plain|cover|sheet|keyboard`로 바탕을, `-toastMessage short|long|overflow`로 문구 길이를 고릅니다.
    private struct ToastPreview: View {
        private enum Scenario: String {
            case plain, cover, sheet, keyboard
        }

        private static let coverImage = URL(
            string: "https://dev-cdn.manyak.app/scenes/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/"
                + "01-프롤로그1-막차의빈자리_378b6ed5.webp"
        )

        @Environment(\.manyakTheme) private var theme
        @Environment(\.manyakToast) private var toast
        @State private var isSheetPresented = false
        @State private var text = ""
        @FocusState private var isFocused: Bool

        private let scenario =
            UserDefaults.standard.string(forKey: "toastScenario").flatMap(Scenario.init(rawValue:)) ?? .plain

        private var message: String {
            switch UserDefaults.standard.string(forKey: "toastMessage") {
            case "long": "네트워크 연결을 확인해주세요. 연결되면 다시 시도할 수 있어요"
            case "overflow":
                "이미지를 올리지 못했어요. 파일 크기가 너무 크거나 지원하지 않는 형식이에요. "
                    + "다른 이미지를 골라 다시 시도해주세요. 계속 실패하면 고객센터로 알려주세요"
            default: "저장했어요"
            }
        }

        var body: some View {
            content
                .sheet(isPresented: $isSheetPresented) {
                    Text(verbatim: "시트 위 토스트")
                        .manyakTextStyle(theme.typography.titleLarge)
                        .frame(maxWidth: .infinity)
                        .manyakSheetContent()
                }
                .task {
                    isSheetPresented = scenario == .sheet
                    isFocused = scenario == .keyboard
                    // 앱이 뜨는 움직임과 겹치지 않게 잠시 뒤 띄웁니다. 움직임을 녹화할 때는 `-toastAutoHide YES`로
                    // 표시 시간이 지나면 사라지게 합니다.
                    try? await Task.sleep(for: .seconds(1.5))
                    if UserDefaults.standard.bool(forKey: "toastAutoHide") {
                        toast?.show(message)
                    } else {
                        toast?.showPinned(message)
                    }
                }
        }

        @ViewBuilder
        private var content: some View {
            switch scenario {
            case .cover:
                ManyakRemoteImage(url: Self.coverImage)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
            case .keyboard:
                VStack {
                    TextField(text: $text) { Text(verbatim: "키보드 위 토스트") }
                        .focused($isFocused)
                        .padding(theme.spacing.controlVertical)
                        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
                    Spacer()
                }
                .padding(theme.spacing.gutter)
                .background(theme.colors.surface)
            case .plain, .sheet:
                ScrollView {
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        ForEach(1..<30) { line in
                            Text(verbatim: "목록 \(line)번째 줄")
                                .manyakTextStyle(theme.typography.bodyMedium)
                                .foregroundStyle(theme.colors.text)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(theme.spacing.gutter)
                }
                .background(theme.colors.surface)
            }
        }
    }
#endif
