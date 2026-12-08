import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import Observation
import SwiftUI

/// 이프 충전 화면입니다. 잔액 상자는 내용과 함께 스크롤하고 세그먼트 컨트롤은 헤더 아래에 닿으면 붙습니다.
///
/// 구매는 App Store 결제만 씁니다. 다른 결제로 이끄는 안내와 링크를 두지 않습니다. 친구 초대 줄은 마이가 만든 줄을 앱 조립 객체가 넘깁니다.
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
            onPurchase: { store.send(.purchase(productID: $0)) },
            onRetryOffers: { store.send(.retryOffers) },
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
                case .purchase(let notice): toast?.show(notice.message, length: notice.toastLength)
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
///
/// 탭마다 잔액 상자, 세그먼트 자리와 그 탭의 내용을 한 목록에 둡니다. 잔액 상자가 헤더 뒤로 올라가 세그먼트 자리가 헤더
/// 바로 아래에 닿으면 세그먼트를 상단 막대에 붙입니다. 붙은 동안 스크롤한 내용은 헤더와 세그먼트를 받친 막대 뒤로 들어가고,
/// 막대 아래 구분선도 붙는 순간부터 보입니다. 탭을 바꾸면 그 탭의 목록이 맨 위에서 시작합니다.
///
/// 세그먼트는 목록 밖에서 하나만 그려 목록의 자리나 막대에 겹칩니다. 탭 목록은 한 번 연 뒤로 살려 두고 고른 것만 보입니다.
/// 탭을 바꿀 때 목록을 새로 만들면 고른 칸이 시스템 유리 효과로 옮겨 가는 움직임이 그 자리에서 끊깁니다.
///
/// 잔액 숫자가 헤더 뒤로 들어가는 만큼 헤더 오른쪽에 같은 잔액이 나타나, 큰 제목이 막대 제목으로 들어가는 것처럼 이어집니다.
struct CreditChargeContent<InviteEntry: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var layout = PinnedTabsLayout()
    /// 목록 전체를 스크롤마다 다시 그리지 않도록 헤더 잔액만 읽는 값을 따로 둡니다.
    @State private var headerBalance = HeaderBalanceReveal()
    @State private var tabsPosition = TabsPosition()
    /// 한 번 연 탭입니다. 그 탭의 목록을 살려 둡니다.
    @State private var openedTabs: Set<CreditChargeTab> = []

    let state: CreditChargeState
    let onSelectTab: (CreditChargeTab) -> Void
    let onClaimAttendance: () -> Void
    let onRefresh: @Sendable (CreditChargeTab) async -> Void
    let onRetryHistory: () -> Void
    let onReachHistoryEnd: () -> Void
    let onRetryHistoryMore: () -> Void
    let onPurchase: (String) -> Void
    let onRetryOffers: () -> Void
    let inviteEntry: InviteEntry

    var body: some View {
        ZStack {
            ForEach(CreditChargeTabPicker.tabs, id: \.self) { tab in
                let isSelected = tab == state.selectedTab
                if isSelected || openedTabs.contains(tab) {
                    tabList(tab, isSelected: isSelected)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                }
            }
        }
        .onChange(of: state.selectedTab, initial: true) { _, tab in openedTabs.insert(tab) }
        // 잔액 상자가 헤더 뒤로 올라가는 동안은 다른 화면 헤더처럼 옅어지고, 세그먼트가 붙어야 막대를 받칩니다.
        .manyakTopBar(isBacked: layout.isPinned) {
            // 막대 위 끝(헤더 아래 끝)입니다. 세그먼트 자리가 여기에 닿으면 붙입니다.
            Color.clear
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).minY
                } action: {
                    layout.barTop = $0
                }
            // 붙은 세그먼트의 자리입니다. 세그먼트는 위에 겹쳐 그립니다.
            BarSpacer().frame(height: layout.isPinned ? layout.tabsHeight : 0)
        }
        // 세그먼트는 목록과 막대 밖에서 한 번만 그리고 목록의 빈 자리나 막대의 빈 자리에 겹칩니다. 목록 안에 두면 탭마다 다른
        // 세그먼트로 바뀌거나 붙을 때 막대로 옮겨 가며 새로 만들어지고, 막대에 두면 쉴 때도 시스템이 막대 뒤 잔액 상자를 흐리게 합니다.
        .overlay(alignment: .top) {
            FollowingTabs(position: tabsPosition, barTop: layout.barTop, isPinned: layout.isPinned) {
                tabs.onGeometryChange(for: CGFloat.self, of: \.size.height) { layout.tabsHeight = $0 }
            }
            // 위에 겹쳐 그린 세그먼트를 VoiceOver가 목록을 다 읽은 뒤가 아니라 목록보다 먼저 읽게 합니다.
            .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
        .background(theme.colors.surface)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HeaderBalance(balance: state.balance, reveal: headerBalance)
            }
            // 누를 수 없는 표시라 시스템이 조작 요소에 두르는 바탕을 두지 않습니다.
            .sharedBackgroundVisibility(.hidden)
        }
    }

    /// 자정이 지나 출석이 초기화됐는데 버튼이 "출석 완료"로 남았을 때 화면을 떠나지 않고 맞추도록 무료 충전은 늘 당겨서
    /// 새로고침할 수 있습니다. 내역은 행이 그려진 상태에만 둡니다. 구매는 상품을 다시 읽는 자리가 실패 안내에 있어 두지 않습니다.
    @ViewBuilder
    private func refreshable(_ list: some View, tab: CreditChargeTab) -> some View {
        switch tab {
        case .freeCharge:
            list.manyakRefreshable { [onRefresh] in await onRefresh(.freeCharge) }
        case .history where ManyakCreditHistoryListModel(state.history).showsRows:
            list.manyakRefreshable { [onRefresh] in await onRefresh(.history) }
        case .history, .purchase:
            list
        }
    }

    /// 탭 하나의 목록입니다. 스크롤 위치는 고른 탭의 목록만 화면에 알립니다.
    private func tabList(_ tab: CreditChargeTab, isSelected: Bool) -> some View {
        ScrollViewReader { proxy in
            refreshable(List { rows(tab, isSelected: isSelected) }, tab: tab)
                .onChange(of: isSelected, initial: true) { _, isSelected in
                    if isSelected {
                        // 고른 목록은 맨 위에 있으므로 세그먼트와 헤더 잔액도 맨 위 자리로 돌려놓습니다. 누른 자리에서 바로 하면
                        // 막대가 줄어드는 동안 아직 고른 것으로 남은 이전 목록의 스크롤 위치가 이 값을 덮습니다.
                        layout.isPinned = false
                        tabsPosition.top = layout.tabsRestTop(gap: theme.spacing.compact)
                        headerBalance.progress = 0
                    } else {
                        // 숨기는 목록을 맨 위로 돌려 두어 다시 고르면 맨 위에서 시작합니다.
                        proxy.scrollTo(Self.balanceRow, anchor: .top)
                    }
                }
        }
        .manyakFeedList()
        // 무료 충전처럼 내용이 짧아도 당겨서 새로고침할 수 있게 둡니다.
        .scrollBounceBehavior(.always)
        .onScrollGeometryChange(for: CGFloat.self, of: \.manyakVisibleHeight) { _, height in
            if isSelected { layout.visibleHeight = height }
        }
        // 빠르게 넘겨 상자 행이 목록에서 빠져도 이어지도록 상자 자리가 아니라 스크롤 위치로 셉니다.
        .onScrollGeometryChange(for: Double.self) {
            [amountRestBottom = layout.amountRestBottom(inset: theme.spacing.gutter), lineHeight = amountLineHeight]
            in
            guard let amountRestBottom else { return 0 }
            return HeaderBalanceReveal.progress(
                amountBottom: amountRestBottom - ($0.contentOffset.y + $0.contentInsets.top),
                barTop: 0,
                lineHeight: lineHeight
            )
        } action: { _, progress in
            if isSelected { headerBalance.progress = progress }
        }
    }

    private static var balanceRow: String { "balance" }

    @ViewBuilder
    private func rows(_ tab: CreditChargeTab, isSelected: Bool) -> some View {
        ManyakCreditBalanceCard(balance: state.balance)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.compact)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { layout.balanceHeight = $0 }
            .manyakPlainRow()
            .id(Self.balanceRow)
        // 세그먼트를 겹쳐 그리는 자리입니다.
        Color.clear
            .frame(height: layout.tabsHeight)
            // 세그먼트는 스크롤 위치가 아니라 이 자리를 따릅니다. 당겨서 새로고침하는 동안 시스템이 위 여백을 늘려 행을
            // 내리는데, 스크롤 위치로 세면 그만큼 세그먼트가 잔액 상자 쪽으로 어긋납니다.
            // 막대를 붙여도 목록의 스크롤 위치는 그대로라 세그먼트 자리도 움직이지 않습니다.
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY
            } action: { minY in
                guard isSelected else { return }
                tabsPosition.top = minY - layout.barTop
                // 스크롤할 때마다가 아니라 붙고 떨어지는 순간에만 화면을 다시 그립니다.
                let isPinned = minY <= layout.barTop
                if layout.isPinned != isPinned { layout.isPinned = isPinned }
            }
            // 목록 안에서만 잔액 상자와 띄웁니다. 막대에 붙으면 다른 화면의 고정 줄처럼 헤더 아래 간격이 세그먼트 여백뿐입니다.
            .padding(.top, theme.spacing.compact)
            .manyakPlainRow()
        switch tab {
        case .purchase:
            PurchaseRows(
                offers: state.offers,
                progress: state.purchase,
                stateHeight: layout.remainingHeight(tabsGap: theme.spacing.compact),
                onPurchase: onPurchase,
                onRetry: onRetryOffers
            )
        case .freeCharge:
            FreeChargeRows(
                attendanceReward: state.attendanceReward,
                attendanceButton: state.attendanceButton,
                onClaimAttendance: onClaimAttendance,
                inviteEntry: inviteEntry
            )
        case .history:
            // 목록이 행마다 셀을 만들도록 행을 감싸는 뷰 없이 바로 둡니다.
            ManyakCreditHistoryRows(
                ManyakCreditHistoryListModel(state.history),
                stateHeight: layout.remainingHeight(tabsGap: theme.spacing.compact),
                onRetry: onRetryHistory,
                onReachEnd: onReachHistoryEnd,
                onRetryMore: onRetryHistoryMore
            )
        }
    }

    /// 상자의 잔액 숫자 한 줄 높이입니다. 숫자가 이만큼 헤더 뒤로 들어가는 동안 헤더 잔액이 나타납니다.
    private var amountLineHeight: CGFloat {
        theme.typography.headlineSmall.metrics(for: dynamicTypeSize).lineHeight
    }

    private var tabs: some View {
        CreditChargeTabPicker(selected: state.selectedTab, onSelect: onSelectTab)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
    }
}

/// 세그먼트를 상단 막대에 붙일지와 내역 안내를 둘 높이를 정하는 목록 배치입니다.
private struct PinnedTabsLayout {
    var balanceHeight: CGFloat = 0
    var tabsHeight: CGFloat = 0
    var visibleHeight: CGFloat = 0
    var barTop: CGFloat = 0
    var isPinned = false

    /// 잔액 상자와 세그먼트 아래에 남은 보이는 높이입니다. 붙은 동안은 보이는 높이에서 막대가 세그먼트 높이를 이미 뺐습니다.
    /// `tabsGap`은 목록 안에서 상자와 세그먼트 사이에 두는 간격입니다.
    func remainingHeight(tabsGap: CGFloat) -> CGFloat {
        max(0, visibleHeight - balanceHeight - tabsGap - (isPinned ? 0 : tabsHeight))
    }

    /// 맨 위에서 세그먼트 자리 위 끝이 헤더 아래 끝보다 얼마나 아래에 있는지입니다. `gap`은 상자와 세그먼트 사이 간격입니다.
    func tabsRestTop(gap: CGFloat) -> CGFloat {
        balanceHeight + gap
    }

    /// 맨 위에서 잔액 숫자 아래 끝이 헤더 아래 끝보다 얼마나 아래에 있는지입니다. 상자를 아직 재지 않았으면 `nil`입니다.
    /// 상자 높이는 위 여백을 포함하고, 숫자는 상자 안쪽 여백(`inset`)만큼 상자 아래 끝보다 위에 있습니다.
    func amountRestBottom(inset: CGFloat) -> CGFloat? {
        balanceHeight > 0 ? balanceHeight - inset : nil
    }
}

/// 세그먼트 자리 위 끝이 헤더 아래 끝보다 얼마나 아래에 있는지입니다. 목록과 함께 스크롤한 만큼 줄어듭니다.
@Observable
@MainActor
private final class TabsPosition {
    var top: CGFloat = 0
}

/// 세그먼트를 붙기 전에는 목록의 세그먼트 자리에, 붙은 동안은 헤더 아래 끝에 둡니다.
///
/// 목록 전체를 스크롤마다 다시 그리지 않도록 스크롤 위치는 이 뷰만 읽습니다.
private struct FollowingTabs<Content: View>: View {
    let position: TabsPosition
    /// 헤더 아래 끝의 화면 좌표입니다.
    let barTop: CGFloat
    let isPinned: Bool
    @ViewBuilder let content: Content
    /// 이 뷰 위 끝의 화면 좌표입니다.
    @State private var top: CGFloat = 0

    var body: some View {
        content
            .offset(y: barTop - top + (isPinned ? 0 : max(0, position.top)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).minY
            } action: {
                top = $0
            }
    }
}

/// 헤더 잔액이 보이는 정도입니다. 0이면 숨기고 1이면 다 보입니다.
@Observable
@MainActor
final class HeaderBalanceReveal {
    var progress = 0.0

    /// 상자의 잔액 숫자가 헤더 아래 끝(`barTop`)에 닿기 시작하면 0에서 오르고 숫자 대부분이 들어가면 1입니다.
    /// 그사이는 스크롤 위치를 그대로 따라 두 잔액이 함께 또렷한 순간이 없습니다.
    ///
    /// 숫자 줄(`lineHeight`)의 위아래 4분의 1은 글자 밖 여백이라 줄 위 끝이 아니라 글자 위 끝이 닿을 때 시작하고,
    /// 글자 아래 끝이 닿기 전에 마칩니다. 헤더 뒤로 들어간 글자는 헤더 가장자리 효과로 옅어집니다.
    nonisolated static func progress(amountBottom: CGFloat, barTop: CGFloat, lineHeight: CGFloat) -> Double {
        let start = barTop + lineHeight * 0.75
        let span = lineHeight * 0.5
        guard span > 0 else { return amountBottom <= barTop ? 1 : 0 }
        return Double(min(max((start - amountBottom) / span, 0), 1))
    }
}

/// 헤더 오른쪽의 작은 잔액입니다. 상자와 같은 규칙으로 모르는 값은 자리표시를 둡니다.
///
/// 같은 잔액을 상자가 이미 읽어 주므로 VoiceOver는 이 표시를 건너뜁니다. 아래에서 살짝 올라오며 나타나
/// 상자의 숫자가 헤더로 들어가는 것처럼 보입니다.
private struct HeaderBalance: View {
    @Environment(\.manyakTheme) private var theme
    let balance: Int?
    let reveal: HeaderBalanceReveal

    var body: some View {
        let progress = reveal.progress
        ManyakCreditAmount(balance, style: \.bodyLargeStrong)
            .fixedSize()
            .opacity(progress)
            .offset(y: (1 - progress) * theme.spacing.compact)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// "구매", "무료 충전", "내역" 순의 세그먼트 컨트롤입니다. VoiceOver에 선택 상태는 시스템이 알립니다.
private struct CreditChargeTabPicker: View {
    let selected: CreditChargeTab
    let onSelect: (CreditChargeTab) -> Void

    static let tabs: [CreditChargeTab] = [.purchase, .freeCharge, .history]

    var body: some View {
        ManyakSegmentedControl(
            Self.tabs.map { ManyakSegment(Self.label($0)) },
            selectedIndex: Self.tabs.firstIndex(of: selected) ?? 0
        ) { onSelect(Self.tabs[$0]) }
    }

    private static func label(_ tab: CreditChargeTab) -> String {
        switch tab {
        case .purchase: String(localized: "credit_charge_tab_purchase", bundle: .module)
        case .freeCharge: String(localized: "credit_charge_tab_free", bundle: .module)
        case .history: String(localized: "credit_charge_history", bundle: .module)
        }
    }
}

/// 무료 충전 탭의 행입니다. 결제 없이 이프를 얻는 두 수단인 출석과 친구 초대만 모읍니다.
private struct FreeChargeRows<InviteEntry: View>: View {
    @Environment(\.manyakTheme) private var theme

    let attendanceReward: Int?
    let attendanceButton: AttendanceButton
    let onClaimAttendance: () -> Void
    let inviteEntry: InviteEntry

    var body: some View {
        AttendanceCard(
            reward: attendanceReward,
            button: attendanceButton,
            onClaim: onClaimAttendance
        )
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.block)
        .manyakPlainRow()
        // 초대 줄은 마이 메뉴와 같은 행을 출석 상자와 같은 회색 상자에 담습니다. 눌림은 상자 모서리 안에서만 그립니다.
        inviteEntry
            .background(theme.colors.surfaceGroupedRow)
            .clipShape(theme.shapes.groupedRow)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.bottom, theme.spacing.screenBottom)
            .manyakPlainRow()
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
        .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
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

/// 상단 막대 안의 빈 자리입니다. SwiftUI의 빈 뷰만 두면 시스템이 그 높이까지 막대 받침과 구분선을 넓히지 않아,
/// 붙은 세그먼트 뒤로 스크롤한 내용이 비칩니다.
private struct BarSpacer: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) {}
}
