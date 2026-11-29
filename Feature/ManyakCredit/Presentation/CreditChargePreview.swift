#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakDesignSystem
    import ManyakNavigation
    import Observation
    import SwiftUI

    /// 이프 충전 화면 확인용 화면입니다. 앱 셸과 라우터가 생기기 전까지 실제 충전 Store로 화면을 띄워 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 시간 뒤 정한 결과를 돌려줍니다. 실행 인자 `-creditChargeScenario <이름>`으로
    /// 캡처할 상태까지 자동으로 진행합니다. 이름은 `ChargeScenario`의 원시 값입니다.
    public struct CreditChargePreview: View {
        @State private var store: CreditChargeStore?
        @State private var scenario = ChargeScenario.notAttended

        public init() {}

        public var body: some View {
            NavigationStack {
                if let store {
                    CreditChargeScreen(store: store) {
                        PreviewInviteRow()
                    }
                }
            }
            .task {
                guard store == nil else { return }
                let name = UserDefaults.standard.string(forKey: "creditChargeScenario") ?? ""
                scenario = ChargeScenario(rawValue: name) ?? .notAttended
                let store = scenario.makeStore()
                self.store = store
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .claiming, .claimed, .claimFailed:
                    store.send(.claimAttendance)
                case .refreshFailed:
                    store.send(.pullToRefresh)
                default:
                    break
                }
            }
        }
    }

    enum ChargeScenario: String {
        /// 오늘 출석하지 않았습니다. "출석 하기"를 누를 수 있습니다.
        case notAttended
        /// 오늘 출석했습니다. "출석 완료" 비활성입니다.
        case attended
        /// 회원 정보와 정책을 받지 못했습니다. 잔액과 보상액 자리에 자리표시, "출석 하기" 비활성입니다.
        case unknown
        /// 회원 정보를 기다리는 중입니다.
        case loading
        /// 출석 요청 중입니다.
        case claiming
        /// 출석 보상을 받고 "출석 완료"로 바뀝니다.
        case claimed
        /// 출석이 실패해 다시 누를 수 있습니다.
        case claimFailed
        /// 당겨서 새로고침이 실패해 받아 둔 잔액을 두고 안내합니다.
        case refreshFailed
        /// 내역 탭으로 처음 엽니다.
        case history

        @MainActor
        func makeStore() -> CreditChargeStore {
            let notAttended = MemberCredit(balance: 3_230, attendedToday: false)
            let attended = MemberCredit(balance: 3_930, attendedToday: true)
            let members: PreviewMembers =
                switch self {
                case .attended: PreviewMembers(attended, initial: attended)
                case .unknown: PreviewMembers(nil)
                case .loading: PreviewMembers(notAttended, delay: .seconds(600))
                case .claimed: PreviewMembers(notAttended, initial: notAttended, later: attended)
                case .refreshFailed: PreviewMembers(nil, initial: notAttended)
                default: PreviewMembers(notAttended, initial: notAttended)
                }
            let attendance = PreviewAttendance(
                result: self == .claimFailed ? .failure(.network) : .success(.rewarded(amount: 700)),
                delay: self == .claiming ? .seconds(600) : .milliseconds(500)
            )
            let policy = PreviewPolicy(self == .unknown || self == .loading ? nil : .preview)
            return CreditChargeStore(
                initialTab: self == .history ? .history : .freeCharge,
                members: members,
                policy: policy,
                attendance: attendance,
                refreshLimiter: MemberCreditRefreshLimiter(clock: SystemClock()),
                analytics: PreviewAnalytics()
            )
        }
    }

    @MainActor
    @Observable
    private final class PreviewPolicy: CreditPolicyAccess {
        let policy: CreditPolicy?

        init(_ policy: CreditPolicy?) {
            self.policy = policy
        }
    }

    extension CreditPolicy {
        fileprivate static let preview = CreditPolicy(
            signupReward: 3_000,
            inviteReward: 1_000,
            inviteMonthlyCap: 10,
            attendanceReward: 700,
            storyCreationCost: 100,
            chatImageCost: 0
        )
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    /// 마이가 만들 친구 초대 줄의 자리입니다.
    private struct PreviewInviteRow: View {
        @Environment(\.manyakTheme) private var theme

        var body: some View {
            Text(verbatim: "친구 초대 줄 자리")
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .frame(maxWidth: .infinity, minHeight: theme.sizes.control, alignment: .leading)
                .padding(.horizontal, theme.spacing.gutter)
        }
    }
#endif
