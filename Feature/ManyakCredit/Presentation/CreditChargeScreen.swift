import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import Observation
import SwiftUI

/// 이프 충전 화면입니다. 잔액과 탭은 위에 고정하고 고른 탭의 내용만 스크롤합니다.
///
/// 구매 탭, 구매 안내와 외부 충전 링크를 두지 않습니다. 친구 초대 줄은 마이가 만든 줄을 앱 조립 객체가 넘깁니다.
public struct CreditChargeScreen<InviteEntry: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.manyakToast) private var toast
    @State private var store: CreditChargeStore
    private let inviteEntry: InviteEntry

    /// 화면 값이 다시 만들어질 때마다 Store도 새로 만들어지지만 SwiftUI는 처음 것만 씁니다.
    /// 그래서 Store는 생성자에서 부수효과를 내지 않고 화면이 보일 때 조회를 시작합니다.
    public init(store: CreditChargeStore, @ViewBuilder inviteEntry: () -> InviteEntry) {
        _store = State(wrappedValue: store)
        self.inviteEntry = inviteEntry()
    }

    public var body: some View {
        CreditChargeContent(
            state: store.state,
            onSelectTab: { store.send(.selectTab($0)) },
            onClaimAttendance: { store.send(.claimAttendance) },
            onRefresh: { [store] tab in await pullToRefresh(store, tab: tab) },
            onRetryHistory: { store.send(.retryHistory) },
            onReachHistoryEnd: { store.send(.reachHistoryEnd) },
            onRetryHistoryMore: { store.send(.retryHistoryMore) },
            inviteEntry: inviteEntry
        )
        .navigationTitle(String(localized: "credit_charge_title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .onDisappear { store.send(.disappeared) }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: store.send(.enteredBackground)
            case .active: store.send(.becameActive)
            default: break
            }
        }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .attendance(let outcome): toast?.show(outcome.message, length: .short)
                case .refreshFailed: toast?.show(CreditText.refreshFailed, length: .short)
                }
            }
        }
    }
}

/// 당겨서 새로고침 표시자는 Store가 그 새로고침을 끝냈다고 알릴 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: CreditChargeStore, tab: CreditChargeTab) async {
    let finished = store.state.finishedPullToRefreshes
    store.send(.pullToRefresh(tab))
    for await done in Observations({ store.state.hasFinishedPullToRefresh(after: finished, on: tab) }) where done {
        return
    }
}

/// 상태만으로 그리는 충전 화면 본문입니다.
struct CreditChargeContent<InviteEntry: View>: View {
    @Environment(\.manyakTheme) private var theme

    let state: CreditChargeState
    let onSelectTab: (CreditChargeTab) -> Void
    let onClaimAttendance: () -> Void
    let onRefresh: @Sendable (CreditChargeTab) async -> Void
    let onRetryHistory: () -> Void
    let onReachHistoryEnd: () -> Void
    let onRetryHistoryMore: () -> Void
    let inviteEntry: InviteEntry

    var body: some View {
        VStack(spacing: 0) {
            ManyakCreditBalanceCard(balance: state.balance)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.compact)
            CreditChargeTabBar(selected: state.selectedTab, onSelect: onSelectTab)
                .padding(.top, theme.spacing.gutter)
            switch state.selectedTab {
            case .freeCharge:
                FreeChargeTab(
                    attendanceReward: state.attendanceReward,
                    attendanceButton: state.attendanceButton,
                    onClaimAttendance: onClaimAttendance,
                    onRefresh: { [onRefresh] in await onRefresh(.freeCharge) },
                    inviteEntry: inviteEntry
                )
            case .history:
                HistoryTab(
                    history: state.history,
                    onRetry: onRetryHistory,
                    onReachEnd: onReachHistoryEnd,
                    onRetryMore: onRetryHistoryMore,
                    onRefresh: { [onRefresh] in await onRefresh(.history) }
                )
                .equatable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
    }
}

/// 내역 탭입니다. 잔액이나 출석이 바뀌어도 내역이 같으면 행 문구를 다시 만들지 않도록 내역만 비교합니다.
///
/// 콜백은 같은 Store로 보내는 일정한 동작이라 비교에서 뺍니다.
private struct HistoryTab: View, Equatable {
    let history: CreditHistoryState
    let onRetry: () -> Void
    let onReachEnd: () -> Void
    let onRetryMore: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        ManyakCreditHistoryList(
            ManyakCreditHistoryListModel(history),
            onRetry: onRetry,
            onReachEnd: onReachEnd,
            onRetryMore: onRetryMore,
            onRefresh: onRefresh
        )
    }

    nonisolated static func == (lhs: HistoryTab, rhs: HistoryTab) -> Bool {
        lhs.history == rhs.history
    }
}

/// "무료 충전", "내역" 순의 밑줄 탭입니다. 누르면 라벨 색과 표시선이 바로 바뀌어 눌림 표시를 두지 않습니다.
private struct CreditChargeTabBar: View {
    @Environment(\.manyakTheme) private var theme

    let selected: CreditChargeTab
    let onSelect: (CreditChargeTab) -> Void

    private static let tabs: [CreditChargeTab] = [.freeCharge, .history]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.tabs, id: \.self) { tab in
                let isSelected = tab == selected
                Button {
                    onSelect(tab)
                } label: {
                    Text(Self.label(tab))
                        .manyakTextStyle(theme.typography.labelLarge)
                        .foregroundStyle(isSelected ? theme.colors.text : theme.colors.textSubtle)
                        .padding(.vertical, theme.spacing.compact)
                        .frame(maxWidth: .infinity, minHeight: theme.sizes.minimumTouchTarget)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(theme.colors.text)
                                    .frame(height: theme.sizes.underlineTabIndicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private static func label(_ tab: CreditChargeTab) -> String {
        switch tab {
        case .freeCharge: String(localized: "credit_charge_tab_free", bundle: .module)
        case .history: String(localized: "credit_charge_history", bundle: .module)
        }
    }
}

/// 무료 충전 탭입니다. 결제 없이 이프를 얻는 두 수단인 출석과 친구 초대만 모읍니다.
///
/// 자정이 지나 출석이 초기화됐는데 버튼이 "출석 완료"로 남았을 때 화면을 떠나지 않고 맞추도록
/// 내용이 짧아도 당겨서 새로고침할 수 있게 둡니다.
private struct FreeChargeTab<InviteEntry: View>: View {
    @Environment(\.manyakTheme) private var theme

    let attendanceReward: Int?
    let attendanceButton: AttendanceButton
    let onClaimAttendance: () -> Void
    let onRefresh: @Sendable () async -> Void
    let inviteEntry: InviteEntry

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                AttendanceCard(
                    reward: attendanceReward,
                    button: attendanceButton,
                    onClaim: onClaimAttendance
                )
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.bottom, theme.spacing.block)
                // 초대 줄은 마이 메뉴와 같은 전체 폭 행이라 가로 여백을 주지 않습니다.
                inviteEntry
            }
            .padding(.top, theme.spacing.gutter)
            .padding(.bottom, theme.spacing.screenBottom)
        }
        .scrollBounceBehavior(.always)
        .manyakRefreshable(action: onRefresh)
    }
}

private struct AttendanceCard: View {
    @Environment(\.manyakTheme) private var theme

    let reward: Int?
    let button: AttendanceButton
    let onClaim: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            AttendanceHeadline(reward: reward)
            VStack(spacing: theme.spacing.gutter) {
                ManyakButton(Self.label(button), fillsWidth: true, action: onClaim)
                    .disabled(!button.isEnabled)
                AttendanceNotes()
            }
        }
        .padding(theme.spacing.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.card)
    }

    private static func label(_ button: AttendanceButton) -> String {
        switch button {
        case .available, .unknown: String(localized: "credit_attendance_claim", bundle: .module)
        case .claiming: String(localized: "credit_attendance_in_progress", bundle: .module)
        case .attended: String(localized: "credit_attendance_done", bundle: .module)
        }
    }
}

/// "매일 출석하고 / 매일 N 이프 받으세요"입니다. 보상액을 모르면 문구는 두고 수치 자리만 골격처럼 맥박칩니다.
private struct AttendanceHeadline: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reward: Int?

    /// 값을 모를 때 수치 자리를 채우는 표시입니다. 대체 금액이 아닙니다.
    private static let placeholder = "000"

    var body: some View {
        Group {
            if let reward {
                headline(amount: CreditText.amount(reward), amountOpacity: 1)
            } else {
                TimelineView(.animation(paused: reduceMotion)) { context in
                    headline(amount: Self.placeholder, amountOpacity: reduceMotion ? 1 : pulse(at: context.date))
                }
                // 자리표시는 실제 값이 아니라 VoiceOver가 수치 없이 읽습니다.
                .accessibilityLabel(Text(Self.sentenceWithoutAmount))
            }
        }
        .manyakTextStyle(theme.typography.titleMediumStrong)
        .foregroundStyle(theme.colors.text)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func headline(amount: String, amountOpacity: Double) -> Text {
        let format = String(localized: "credit_attendance_headline", bundle: .module)
        let parts = format.components(separatedBy: "%@")
        guard parts.count == 2 else { return Text(Self.sentence(amount: amount)) }
        var number = AttributedString(amount)
        number.swiftUI.foregroundColor = theme.colors.text.opacity(amountOpacity)
        return Text(AttributedString(parts[0]) + number + AttributedString(parts[1]))
    }

    private static var sentenceWithoutAmount: String {
        String(localized: "credit_attendance_headline", bundle: .module)
            .components(separatedBy: "%@")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
    }

    private static func sentence(amount: String) -> String {
        String(format: String(localized: "credit_attendance_headline", bundle: .module), amount)
    }

    /// 골격과 같은 맥박입니다. 불투명도 1과 0.5 사이를 한 방향 `skeletonPulseMillis`로 오갑니다.
    private func pulse(at date: Date) -> Double {
        let period = Double(theme.motion.skeletonPulseMillis) / 1000
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period * 2) / period
        let progress = phase < 1 ? phase : 2 - phase
        let eased = (1 - cos(.pi * progress)) / 2
        return 1 - 0.5 * eased
    }
}

/// 버튼 아래 안내입니다. 초기화 주기를 먼저 알리고 사용 기한을 뒤에 둡니다.
private struct AttendanceNotes: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.hairline) {
            Text(String(localized: "credit_attendance_note_reset", bundle: .module))
            Text(String(localized: "credit_attendance_note_expiry", bundle: .module))
        }
        .manyakTextStyle(theme.typography.bodySmall)
        .foregroundStyle(theme.colors.textSubtle)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
