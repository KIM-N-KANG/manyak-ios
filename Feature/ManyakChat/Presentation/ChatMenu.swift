import Foundation
import LinkPresentation
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 헤더 더보기가 여는 채팅 메뉴 시트의 내용입니다. 왼쪽 정렬 제목, 잔액 카드, 새 채팅과 공유와 신고, 삭제 순입니다.
///
/// 항목을 누르면 화면이 시트를 먼저 닫고 다 닫힌 뒤 그 항목을 보냅니다. 닫히는 중에 다른 시트를 띄우면 시스템이 무시합니다.
/// 아이콘과 글자는 본문 글자색이고 삭제만 위험 색입니다. 요청 중인 항목은 진행 표시 대신 비활성으로 둡니다.
struct ChatMenuSheet: View {
    @Environment(\.manyakTheme) private var theme

    /// 모르면 숫자 자리에 자리표시를 둡니다. 0으로 바꿔 보이지 않습니다.
    let balance: Int?
    /// 참조 스토리가 있을 때만 새 채팅과 신고를 둡니다.
    let hasStory: Bool
    let menu: ChatMenuState
    /// 포크한 방이 쌓이는 중에는 방을 바꾸는 새 채팅과 삭제를 막습니다.
    let isForking: Bool
    let onChoose: (ChatMenuIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            Text(ChatText.menu)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            creditCard
            VStack(spacing: 0) {
                if hasStory {
                    ChatMenuRow(ChatText.newChat, icon: .commentPlus) { onChoose(.newChat) }
                        .disabled(menu.isStartingNewChat || isForking)
                }
                ChatMenuRow(ChatText.share, icon: .share) { onChoose(.share) }
                    .disabled(menu.isSharing)
                if hasStory {
                    ChatMenuRow(StoryReportLabels.action, icon: .alertTriangle) { onChoose(.report) }
                }
                ChatMenuRow(ChatText.delete, icon: .delete, isDestructive: true) { onChoose(.delete) }
                    .disabled(menu.isStartingNewChat || isForking)
            }
        }
    }

    /// 잔액과 내역, 충전 버튼입니다. 접근성 크기에서는 버튼을 잔액 아래로 내립니다.
    private var creditCard: some View {
        ChatAdaptiveStack(spacing: theme.spacing.component) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(ChatText.creditLabel)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                ManyakCreditAmount(balance, style: \.titleMediumStrong)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: theme.spacing.compact) {
                ManyakButton(ChatText.creditHistoryButton, role: .neutral, controlSize: .regular) {
                    onChoose(.openHistory)
                }
                .accessibilityLabel(ChatText.creditHistory)
                ManyakButton(ChatText.creditChargeButton, controlSize: .regular) { onChoose(.charge) }
                    .accessibilityLabel(ChatText.creditCharge)
            }
        }
        .padding(theme.spacing.gutter)
        .background(theme.colors.backgroundNeutralRaised, in: theme.shapes.card)
    }
}

/// 메뉴 시트의 항목 한 줄입니다. 아이콘과 글자는 본문 글자색, 위험 항목은 둘 다 textDanger, 비활성이면 textDisabled입니다.
private struct ChatMenuRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let label: String
    let icon: ManyakIcon
    let isDestructive: Bool
    let action: () -> Void

    init(_ label: String, icon: ManyakIcon, isDestructive: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.isDestructive = isDestructive
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.component) {
                Image(icon)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                    .accessibilityHidden(true)
                Text(label)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(color)
            .padding(.horizontal, theme.spacing.compact)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.control)
            .contentShape(theme.shapes.menuItem)
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
    }

    private var color: Color {
        guard isEnabled else { return theme.colors.textDisabled }
        return isDestructive ? theme.colors.textDanger : theme.colors.text
    }
}

/// 메뉴의 이프 내역입니다. 화면 높이의 70% 시트에 충전 화면의 내역 탭과 같은 목록을 둡니다.
struct ChatCreditHistorySheet: View {
    @Environment(\.manyakTheme) private var theme

    let history: CreditHistoryState
    /// 새로고침을 누를 때마다 늘어 목록을 맨 위에서 다시 그립니다.
    let refreshCount: Int
    let onIntent: (ChatMenuIntent) -> Void

    var body: some View {
        NavigationStack {
            ManyakCreditHistoryList(
                ManyakCreditHistoryListModel(history),
                onRetry: { onIntent(.history(.load)) },
                onReachEnd: { onIntent(.history(.reachEnd)) },
                onRetryMore: { onIntent(.history(.retryMore)) }
            )
            .id(refreshCount)
            .navigationTitle(ChatText.creditHistory)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // 시스템 강조색 대신 다른 막대 아이콘과 같은 text 색으로 둡니다.
                    Button(role: .close) { onIntent(.closeHistory) }
                        .tint(theme.colors.text)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isRefreshing {
                        ProgressView()
                            .accessibilityLabel(ChatText.creditHistoryRefreshing)
                    } else {
                        Button(ChatText.creditHistoryRefresh) { onIntent(.history(.refresh)) }
                            // 앱 글자 스타일을 풀어 시스템 막대 글자로 보입니다. 큰 글자에서 막대 밖으로 밀리지 않습니다.
                            .font(nil)
                            .lineHeight(nil)
                            .tracking(0)
                            // 첫 조회 중이거나 첫 조회가 실패하면 다시 읽을 목록이 없습니다.
                            .disabled(!isLoaded)
                    }
                }
            }
        }
        .presentationDetents([.fraction(0.7)])
    }

    private var isLoaded: Bool {
        if case .loaded = history.content { return true }
        return false
    }

    private var isRefreshing: Bool {
        if case .loaded(let list) = history.content { return list.isRefreshing }
        return false
    }
}

extension ManyakCreditHistoryListModel {
    /// 충전 화면의 내역 탭과 같은 변환입니다. 기능 타깃끼리 참조하지 않아 채팅에 같은 변환을 둡니다.
    init(_ state: CreditHistoryState) {
        switch state.content {
        case .loading:
            self = .loading
        case .failed:
            self = .failed
        case .loaded(let list):
            self = .loaded(
                rows: list.items.map(ManyakCreditHistoryRowModel.init),
                tail: Tail(list.tail),
                loadsMoreAtEnd: list.loadsMoreAtEnd
            )
        }
    }
}

extension ManyakCreditHistoryListModel.Tail {
    fileprivate init(_ tail: CreditHistoryState.Tail) {
        switch tail {
        case .idle: self = .idle
        case .loading: self = .loading
        case .failed: self = .failed
        }
    }
}

extension ManyakCreditHistoryRowModel {
    fileprivate init(_ transaction: CreditTransaction) {
        self.init(
            reason: transaction.reasonLabel,
            subtitle: transaction.subtitle,
            dateLine: transaction.dateLine,
            amount: transaction.amountText,
            isEarned: transaction.isEarned
        )
    }
}

/// 발급한 공유 글을 시스템 공유 시트로 넘깁니다. SwiftUI `ShareLink`는 누르기 전에 글이 있어야 해 발급 뒤 띄우는 데 쓰지 못합니다.
struct ChatSharePresenter: UIViewControllerRepresentable {
    let message: ChatShareMessage?
    let onFinish: () -> Void

    final class Coordinator {
        /// 띄운 글입니다. 공유 시트가 닫혀 글이 비면 함께 비웁니다.
        var presented: ChatShareMessage?
        weak var activity: UIActivityViewController?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UIViewController {
        UIViewController()
    }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        let coordinator = context.coordinator
        guard let message else {
            coordinator.presented = nil
            // 외부 진입이 글을 비우면 떠 있는 공유 시트도 걷습니다.
            if let activity = coordinator.activity, activity.presentingViewController != nil {
                activity.dismiss(animated: false)
            }
            return
        }
        guard coordinator.presented == nil else { return }
        coordinator.presented = message
        let activity = UIActivityViewController(activityItems: [ChatShareItem(message)], applicationActivities: nil)
        activity.completionWithItemsHandler = { _, _, _, _ in onFinish() }
        coordinator.activity = activity
        // 갱신 중에는 띄울 수 없어 다음 차례로 미룹니다.
        DispatchQueue.main.async {
            // 발급 사이에 내역이나 신고 시트가 떴으면 그 위에 띄웁니다.
            guard let top = Self.topPresenter(from: host) else {
                onFinish()
                return
            }
            top.present(activity, animated: true)
        }
    }

    /// 닫히는 중인 화면 위에는 띄울 수 없어 그 아래에서 멈춥니다. 띄울 곳이 없으면 `nil`입니다.
    private static func topPresenter(from host: UIViewController) -> UIViewController? {
        guard host.viewIfLoaded?.window != nil else { return nil }
        var top: UIViewController = host
        while let parent = top.parent ?? top.presentingViewController { top = parent }
        while let presented = top.presentedViewController {
            guard !presented.isBeingDismissed else { return presented.presentingViewController }
            top = presented
        }
        return top.isBeingDismissed ? nil : top
    }
}

/// 공유 시트 머리에는 스토리 제목, 받는 앱에는 안내 문장과 링크를 넘깁니다.
private final class ChatShareItem: NSObject, UIActivityItemSource {
    private let message: ChatShareMessage

    init(_ message: ChatShareMessage) {
        self.message = message
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
        message.text
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        message.text
    }

    func activityViewController(
        _ controller: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        message.title
    }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = message.title
        return metadata
    }
}
