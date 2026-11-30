#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakDesignSystem
    import SwiftUI
    import Synchronization

    /// 신고 시트 확인용 화면입니다. 진입 화면이 생기기 전까지 시트 동작을 여기서 확인합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 시간 뒤 정한 결과를 돌려줍니다. 실행 인자 `-storyReportScenario <이름>`으로
    /// 캡처할 상태까지 자동으로 진행합니다. 이름은 `Scenario`의 원시 값입니다.
    public struct StoryReportSheetPreview: View {
        @Environment(\.manyakToast) private var toast
        @State private var model: PreviewModel?

        public init() {}

        public var body: some View {
            // 내용이 없는 `Group`은 나타나지 않아 `task`가 돌지 않으므로 빈 바탕을 깝니다.
            ZStack {
                Color.clear
                if let model {
                    PreviewContent(model: model)
                }
            }
            .task {
                guard model == nil else { return }
                let model = PreviewModel(showToast: { [toast] in toast?.show($0, length: .short) })
                self.model = model
                await model.run(Scenario(rawValue: UserDefaults.standard.string(forKey: "storyReportScenario") ?? ""))
            }
        }
    }

    enum Scenario: String {
        /// 사유를 고르고 이모지가 섞인 상세를 상한 가까이 넣습니다.
        case filled
        case sending
        case failed
        case submitted
        /// 전송 중 외부 진입으로 닫은 뒤 다시 열어 사유를 고릅니다.
        case reopenPending
        /// 같은 차례에 열기를 두 번 보냅니다.
        case doubleOpen
    }

    @MainActor
    @Observable
    final class PreviewModel {
        let store: PreviewStore
        let analytics = PreviewAnalytics()
        let reports = PreviewReports()

        init(showToast: @escaping @MainActor (String) -> Void) {
            let submitter = StoryReportSubmitter(
                reports: reports,
                analytics: analytics,
                crashes: analytics,
                showToast: showToast
            )
            store = PreviewStore(
                controller: StoryReportController(source: .storyDetail, submitter: submitter, analytics: analytics)
            )
        }

        func send(_ intent: StoryReportIntent) {
            store.send(.report(intent))
        }

        var fails = false {
            didSet { reports.fails = fails }
        }
        var dismissesAfterSubmit = false

        /// 상세의 UTF-16 길이가 498이 되도록 한글과 이모지를 섞습니다. 이어서 한글 세 글자를 넣으면 상한을 넘습니다.
        static let nearLimitDetail = String(repeating: "부적절한 장면이 있어요 🙁 ", count: 31) + "👍"

        func run(_ scenario: Scenario?) async {
            guard let scenario else { return }
            if scenario == .doubleOpen {
                send(.open(storyId: "story-1"))
                send(.open(storyId: "story-2"))
                return
            }
            fails = scenario == .failed
            reports.delay = scenario == .failed || scenario == .submitted ? .milliseconds(300) : .seconds(30)
            send(.open(storyId: "story-1"))
            send(.selectReason(.inappropriate))
            send(.changeDetail(Self.nearLimitDetail))
            guard scenario != .filled else { return }
            try? await Task.sleep(for: .seconds(1))
            send(.submit)
            guard scenario == .reopenPending else { return }
            try? await Task.sleep(for: .seconds(1))
            send(.dismissForExternalEntry)
            try? await Task.sleep(for: .seconds(1))
            send(.open(storyId: "story-1"))
            send(.selectReason(.etc))
        }
    }

    private struct PreviewContent: View {
        @Environment(\.manyakTheme) private var theme
        @Bindable var model: PreviewModel

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    ManyakButton("신고 열기", role: .neutral, fillsWidth: true) {
                        model.send(.open(storyId: "story-1"))
                    }
                    ManyakButton("연달아 두 번 열기", role: .neutral, fillsWidth: true) {
                        model.send(.open(storyId: "story-1"))
                        model.send(.open(storyId: "story-2"))
                    }
                    ManyakButton(
                        model.fails ? "응답: 실패" : "응답: 접수",
                        role: .neutral,
                        fillsWidth: true
                    ) { model.fails.toggle() }
                    ManyakButton("전송 2초 뒤 외부 진입으로 닫기", role: .neutral, fillsWidth: true) {
                        model.reports.delay = .seconds(10)
                        model.dismissesAfterSubmit = true
                    }
                    ForEach(Array(model.analytics.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .manyakTextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
                .padding(theme.spacing.gutter)
            }
            .background(theme.colors.surface)
            .storyReportSheet(model.store.state.report) { intent in
                model.send(intent)
                if intent == .submit, model.dismissesAfterSubmit {
                    model.dismissesAfterSubmit = false
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        model.send(.dismissForExternalEntry)
                    }
                }
            }
        }
    }

    @MainActor
    final class PreviewStore: MviStore<PreviewStore.Intent, PreviewStore.Event, PreviewStore.State, Never> {
        enum Intent: Sendable {
            case report(StoryReportIntent)
        }

        enum Event: Sendable {
            case report(StoryReportEvent)
        }

        struct State {
            var report = StoryReportState()
        }

        private let controller: StoryReportController

        init(controller: StoryReportController) {
            self.controller = controller
            super.init(initialState: State())
        }

        override func handle(_ intent: Intent) async {
            switch intent {
            case .report(let reportIntent):
                controller.handle(reportIntent, state: state.report, store: self) { .report($0) }
            }
        }

        override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
            var next = state
            switch event {
            case .report(let reportEvent):
                next.report = state.report.reduced(reportEvent)
            }
            return next
        }
    }

    /// 보낸 분석 이벤트를 화면에 한 줄씩 보입니다.
    @MainActor
    @Observable
    final class PreviewAnalytics: AnalyticsTracking, CrashReporting {
        private(set) var lines: [String] = []

        nonisolated func track(_ event: AnalyticsEvent) {
            // 컨트롤러와 제출기는 메인 액터에서만 부릅니다.
            MainActor.assumeIsolated {
                let properties = event.properties.keys.sorted().map {
                    "\($0)=\(event.properties[$0].map { "\($0)" } ?? "")"
                }
                lines.append(([event.name] + properties).joined(separator: " "))
            }
        }

        nonisolated func setCrashKeys(_ keys: CrashKeys) {}

        nonisolated func recordNonFatal(_ error: DomainError) {}
    }

    /// 요청 대신 정한 시간 뒤 정한 결과를 돌려줍니다.
    final class PreviewReports: StoryReporting {
        private struct Settings {
            var fails = false
            var delay: Duration = .seconds(3)
        }

        private let settings = Mutex(Settings())

        var fails: Bool {
            get { settings.withLock { $0.fails } }
            set { settings.withLock { $0.fails = newValue } }
        }

        var delay: Duration {
            get { settings.withLock { $0.delay } }
            set { settings.withLock { $0.delay = newValue } }
        }

        func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
            do {
                try await Task.sleep(for: delay)
            } catch {
                throw CancellationError()
            }
            return fails ? .failure(.network) : .success(())
        }
    }

    #Preview {
        StoryReportSheetPreview()
            .manyakToastOverlay(ManyakToastCenter())
            .manyakTheme()
    }
#endif
