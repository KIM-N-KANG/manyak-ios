#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakDesignSystem
    import ManyakNavigation
    import Observation
    import Synchronization
    import SwiftUI

    /// 이프 충전 화면 확인용 화면입니다. 앱 셸과 라우터가 생기기 전까지 실제 충전 Store로 화면을 띄워 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 시간 뒤 정한 결과를 돌려줍니다. 실행 인자 `-creditChargeScenario <이름>`으로
    /// 캡처할 상태까지 자동으로 진행합니다. 이름은 `ChargeScenario`의 원시 값입니다. 내역 첫 페이지는
    /// `-previewLoadDelay`만큼 더 늦게 받습니다.
    public struct CreditChargePreview: View {
        @State private var path = [0]

        public init() {}

        /// 앱처럼 스택에 쌓은 하위 화면으로 띄워 뒤로 버튼과 왼쪽 제목이 앱과 같습니다.
        public var body: some View {
            NavigationStack(path: $path) {
                Color.clear
                    .navigationDestination(for: Int.self) { _ in
                        PushedCreditCharge()
                    }
            }
        }
    }

    private struct PushedCreditCharge: View {
        @State private var store: CreditChargeStore?

        var body: some View {
            Group {
                if let store {
                    CreditChargeScreen(store: store) {
                        PreviewInviteRow()
                    }
                }
            }
            .toolbarRole(.editor)
            .task {
                guard store == nil else { return }
                let name = UserDefaults.standard.string(forKey: "creditChargeScenario") ?? ""
                let scenario = ChargeScenario(rawValue: name) ?? .notAttended
                let store = scenario.makeStore()
                self.store = store
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .claiming, .claimed, .claimFailed:
                    store.send(.claimAttendance)
                case .refreshFailed:
                    store.send(.pullToRefresh(.freeCharge))
                case .historyRefreshFailed:
                    store.send(.pullToRefresh(.history))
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
        /// 내역 탭으로 처음 엽니다. 목록 끝에 닿으면 마지막 페이지를 이어 읽습니다.
        case history
        /// 내역 첫 페이지를 기다리는 중입니다.
        case historyLoading
        /// 내역 첫 페이지를 받지 못했습니다.
        case historyFailed
        /// 내역이 없습니다.
        case historyEmpty
        /// 내역 다음 페이지를 받지 못해 목록 아래에 다시 시도를 둡니다.
        case historyMoreFailed
        /// 내역 당겨서 새로고침이 실패해 보던 목록을 두고 안내합니다.
        case historyRefreshFailed
        /// 첫 페이지가 화면을 채우지 못해 끝이 보인 채로 다음 페이지를 이어 읽습니다.
        case historyShortPage

        private var opensHistory: Bool {
            switch self {
            case .history, .historyLoading, .historyFailed, .historyEmpty, .historyMoreFailed,
                .historyRefreshFailed, .historyShortPage:
                true
            default:
                false
            }
        }

        private var transactions: PreviewTransactions {
            let first = CreditTransactionPage(items: .previewFirstPage, nextCursor: CreditHistoryCursor("preview-2"))
            let last = CreditTransactionPage(items: .previewLastPage, nextCursor: nil)
            return switch self {
            case .historyLoading: PreviewTransactions(first: [.success(first)], delay: .seconds(600))
            case .historyFailed: PreviewTransactions(first: [.failure(.network)])
            case .historyEmpty:
                PreviewTransactions(first: [.success(CreditTransactionPage(items: [], nextCursor: nil))])
            case .historyMoreFailed: PreviewTransactions(first: [.success(first)], next: .failure(.network))
            case .historyRefreshFailed: PreviewTransactions(first: [.success(first), .failure(.network)])
            case .historyShortPage:
                PreviewTransactions(
                    first: [
                        .success(
                            CreditTransactionPage(
                                items: Array([CreditTransaction].previewFirstPage.prefix(2)),
                                nextCursor: CreditHistoryCursor("preview-2")
                            )
                        )
                    ],
                    next: .success(last)
                )
            default: PreviewTransactions(first: [.success(first)], next: .success(last))
            }
        }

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
                initialTab: opensHistory ? .history : .freeCharge,
                members: members,
                policy: policy,
                attendance: attendance,
                transactions: transactions,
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

    /// 커서 없는 요청은 `first`를 차례로 돌려주고 마지막 값을 되풀이합니다. 커서가 있으면 `next`입니다.
    private final class PreviewTransactions: CreditTransactionReader {
        private let first: [DomainResult<CreditTransactionPage>]
        private let next: DomainResult<CreditTransactionPage>
        private let delay: Duration
        private let firstReads = Mutex(0)

        init(
            first: [DomainResult<CreditTransactionPage>],
            next: DomainResult<CreditTransactionPage> = .success(CreditTransactionPage(items: [], nextCursor: nil)),
            delay: Duration = .milliseconds(500)
        ) {
            self.first = first
            self.next = next
            self.delay = delay
        }

        func transactions(
            after cursor: CreditHistoryCursor?
        ) async throws(CancellationError) -> DomainResult<CreditTransactionPage> {
            var index: Int?
            if cursor == nil {
                index = firstReads.withLock { reads in
                    defer { reads += 1 }
                    return reads
                }
            }
            do {
                try await Task.sleep(for: delay)
            } catch {
                throw CancellationError()
            }
            guard let index else { return next }
            try await debugPreviewLoadDelay()
            return first[min(index, first.count - 1)]
        }
    }

    extension [CreditTransaction] {
        fileprivate static let previewFirstPage: [CreditTransaction] = [
            .preview(.spend, .chatTurn, 20, title: "달빛 아래의 약속", created: "2026-11-29T03:10:00Z"),
            .preview(.spend, .chatImage, 50, title: "달빛 아래의 약속", created: "2026-11-29T03:05:00Z"),
            .preview(
                .earn,
                .attendanceReward,
                700,
                created: "2026-11-28T15:10:00Z",
                expires: "2026-12-28T15:10:00Z"
            ),
            .preview(.spend, .storyCreation, 100, created: "2026-11-28T09:00:00Z"),
            .preview(.earn, .refund, 100, created: "2026-11-28T08:59:00Z"),
            .preview(.expire, .expire, 300, created: "2026-11-27T16:00:00Z", expires: "2026-11-27T15:00:00Z"),
            .preview(.earn, .purchase, 5_000, created: "2026-11-26T11:00:00Z", expires: "2027-11-26T11:00:00Z"),
            .preview(.expire, .purchaseReversal, 5_000, created: "2026-11-26T12:00:00Z"),
            .preview(.earn, .unknown, 1_000, created: "2026-11-25T02:00:00Z"),
            .preview(.spend, .chatTurn, 20, title: "끝나지 않는 겨울의 왕국과 마지막 기사", created: "2026-11-24T10:00:00Z"),
            .preview(.earn, .inviteReward, 1_000, created: "2026-11-23T06:00:00Z", expires: "2026-12-23T06:00:00Z"),
            .preview(.earn, .signupReward, 3_000, created: "2026-11-20T06:00:00Z", expires: "2026-12-20T06:00:00Z"),
        ]

        fileprivate static let previewLastPage: [CreditTransaction] = [
            .preview(.spend, .chatTurn, 20, title: "달빛 아래의 약속", created: "2026-11-19T03:10:00Z"),
            .preview(.spend, .chatTurn, 20, title: "달빛 아래의 약속", created: "2026-11-19T03:00:00Z"),
            .preview(.earn, .attendanceReward, 700, created: "2026-11-18T15:10:00Z", expires: "2026-12-18T15:10:00Z"),
        ]
    }

    extension CreditTransaction {
        fileprivate static func preview(
            _ type: CreditTransactionType,
            _ reason: CreditTransactionReason,
            _ amount: Int,
            title: String? = nil,
            created: String,
            expires: String? = nil
        ) -> CreditTransaction {
            CreditTransaction(
                type: type,
                reason: reason,
                amount: amount,
                title: title,
                createdAt: (try? Date(created, strategy: .iso8601)) ?? .now,
                expiresAt: expires.flatMap { try? Date($0, strategy: .iso8601) }
            )
        }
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
