#if DEBUG
    import ManyakCommon
    import ManyakDesignSystem
    import Observation
    import SwiftUI

    /// 이프 부족 시트 확인용 화면입니다. 채팅과 제작 화면이 생기기 전까지 실제 부족 절차로 시트를 띄워 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 시간 뒤 정한 결과를 돌려줍니다. 실행 인자 `-creditShortageScenario <이름>`으로
    /// 캡처할 상태까지 자동으로 진행합니다. 이름은 `Scenario`의 원시 값입니다.
    public struct CreditShortageSheetPreview: View {
        @Environment(\.manyakToast) private var toast
        @State private var model: PreviewModel?

        public init() {}

        public var body: some View {
            Group {
                if let model {
                    PreviewContent(model: model)
                }
            }
            .task {
                guard model == nil else { return }
                let scenario = Scenario(rawValue: UserDefaults.standard.string(forKey: "creditShortageScenario") ?? "")
                let model = PreviewModel(scenario: scenario ?? .notAttended)
                self.model = model
                await model.run(scenario, showToast: { [toast] in toast?.show($0, length: .short) })
            }
        }
    }

    enum Scenario: String {
        /// 오늘 출석하지 않았습니다. 출석 체크하기가 보입니다.
        case notAttended
        /// 오늘 출석했습니다. 이프 충전하기와 닫기만 보입니다.
        case attended
        /// 회원 정보를 받지 못해 출석 여부를 모릅니다. 이프 충전하기와 닫기만 보입니다.
        case unknown
        /// 출석 요청 중입니다.
        case claiming
        /// 출석이 실패해 시트에 머물고 실패를 안내합니다.
        case claimFailed
        /// 출석 보상을 받고 시트를 닫습니다.
        case claimed
        /// 충전으로 떠날 준비 중입니다.
        case charging
    }

    @MainActor
    @Observable
    final class PreviewModel {
        let store: PreviewStore

        init(scenario: Scenario) {
            let credit: MemberCredit? =
                switch scenario {
                case .attended: MemberCredit(balance: 120, attendedToday: true)
                case .unknown: nil
                default: MemberCredit(balance: 120, attendedToday: false)
                }
            let members = PreviewMembers(credit)
            let attendance = PreviewAttendance(
                result: scenario == .claimFailed ? .failure(.network) : .success(.rewarded(amount: 250)),
                delay: scenario == .claiming ? .seconds(60) : .milliseconds(500)
            )
            store = PreviewStore(
                leaveDelay: scenario == .charging ? .seconds(60) : .milliseconds(500),
                controller: CreditShortageController(
                    attendance: attendance,
                    members: members,
                    event: { .shortage($0) },
                    effect: { .attendance($0) }
                )
            )
        }

        func send(_ intent: CreditShortageIntent) {
            store.send(.shortage(intent))
        }

        func run(_ scenario: Scenario?, showToast: @escaping @MainActor (String) -> Void) async {
            Task { [store] in
                for await effect in store.effects() {
                    if case .attendance(let outcome) = effect {
                        showToast(outcome.message)
                    }
                }
            }
            guard let scenario else { return }
            send(.open)
            try? await Task.sleep(for: .seconds(1))
            switch scenario {
            case .claiming, .claimFailed, .claimed:
                send(.claimAttendance)
            case .charging:
                send(.charge)
            case .notAttended, .attended, .unknown:
                break
            }
        }
    }

    private struct PreviewContent: View {
        @Environment(\.manyakTheme) private var theme
        let model: PreviewModel

        var body: some View {
            let sheet = model.store.state.shortage.sheet
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ManyakCreditAmount(120, style: \.headlineSmall)
                ManyakCreditAmount(nil, style: \.headlineSmall)
                ManyakButton("부족 시트 열기", role: .neutral, fillsWidth: true) {
                    model.send(.open)
                }
                Spacer()
            }
            .padding(theme.spacing.gutter)
            .background(theme.colors.surface)
            .manyakCreditShortageSheet(
                ManyakCreditShortageSheetModel(
                    isPresented: sheet != nil,
                    showsAttendance: sheet?.showsAttendance ?? false,
                    isClaimingAttendance: sheet?.phase == .claimingAttendance,
                    isCharging: sheet?.phase == .charging
                ),
                onCharge: { model.send(.charge) },
                onClaimAttendance: { model.send(.claimAttendance) },
                onClose: { model.send(.close) }
            )
        }
    }

    @MainActor
    final class PreviewStore: MviStore<PreviewStore.Intent, PreviewStore.Event, PreviewStore.State, PreviewStore.Effect>
    {
        enum Intent: Sendable {
            case shortage(CreditShortageIntent)
        }

        enum Event: Sendable {
            case shortage(CreditShortageEvent)
        }

        struct State {
            var shortage = CreditShortageState()
        }

        enum Effect: Sendable {
            case attendance(AttendanceOutcome)
            case openCharge
        }

        private let controller: CreditShortageController<Event, Effect>
        private let leaveDelay: Duration

        init(leaveDelay: Duration, controller: CreditShortageController<Event, Effect>) {
            self.leaveDelay = leaveDelay
            self.controller = controller
            super.init(initialState: State())
        }

        override func handle(_ intent: Intent) async {
            switch intent {
            case .shortage(let shortageIntent):
                let delay = leaveDelay
                controller.handle(shortageIntent, state: state.shortage, store: self) {
                    output throws(CancellationError) in
                    try? await Task.sleep(for: delay)
                    if Task.isCancelled { throw CancellationError() }
                    await output.emit(.openCharge)
                    return true
                }
            }
        }

        override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
            var next = state
            switch event {
            case .shortage(let shortageEvent):
                next.shortage = state.shortage.reduced(shortageEvent)
            }
            return next
        }
    }

    struct PreviewAttendance: AttendanceClaimer {
        let result: DomainResult<AttendanceResult>
        let delay: Duration

        func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult> {
            try? await Task.sleep(for: delay)
            return result
        }
    }

    @MainActor
    @Observable
    final class PreviewMembers: MemberCreditAccess {
        private(set) var memberCredit: MemberCredit?
        @ObservationIgnored private let refreshed: MemberCredit?
        @ObservationIgnored private let later: MemberCredit?
        @ObservationIgnored private let delay: Duration
        @ObservationIgnored private var reads = 0

        /// - Parameters:
        ///   - credit: 다시 읽기가 돌려줄 값입니다. `nil`이면 다시 읽기가 실패합니다.
        ///   - later: 있으면 두 번째 다시 읽기부터 이 값을 돌려줍니다. 출석 뒤 다시 읽기를 흉내 냅니다.
        init(
            _ credit: MemberCredit?,
            initial: MemberCredit? = nil,
            later: MemberCredit? = nil,
            delay: Duration = .milliseconds(300)
        ) {
            refreshed = credit
            memberCredit = initial
            self.later = later
            self.delay = delay
        }

        func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
            reads += 1
            try? await Task.sleep(for: delay)
            if reads > 1, let later {
                memberCredit = later
                return .success(later)
            }
            guard let refreshed else { return .failure(.network) }
            memberCredit = refreshed
            return .success(refreshed)
        }
    }
#endif
