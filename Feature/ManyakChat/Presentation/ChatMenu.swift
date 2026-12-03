import Foundation
import LinkPresentation
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 헤더 더보기가 여는 채팅 메뉴 시트의 항목입니다. 시트는 공용 옵션 시트이고 머리 내용은 잔액 카드입니다.
enum ChatMenuItem: Hashable {
    case history
    case charge
    case newChat
    case share
    case report
    case delete

    var intent: ChatMenuIntent {
        switch self {
        case .history: .openHistory
        case .charge: .charge
        case .newChat: .newChat
        case .share: .share
        case .report: .report
        case .delete: .delete
        }
    }

    /// 새 채팅과 공유와 신고, 삭제 순입니다. 요청 중인 항목은 진행 표시 대신 비활성으로 둡니다.
    ///
    /// - Parameters:
    ///   - hasStory: 참조 스토리가 있을 때만 새 채팅과 신고를 둡니다.
    ///   - isForking: 포크한 방이 쌓이는 중에는 방을 바꾸는 새 채팅과 삭제를 막습니다.
    static func options(hasStory: Bool, menu: ChatMenuState, isForking: Bool) -> [ManyakOption<ChatMenuItem>] {
        let changesRoom = menu.isStartingNewChat || isForking
        var options: [ManyakOption<ChatMenuItem>] = []
        if hasStory {
            options.append(ManyakOption(.newChat, label: ChatText.newChat, icon: .commentPlus, isDisabled: changesRoom))
        }
        options.append(ManyakOption(.share, label: ChatText.share, icon: .share, isDisabled: menu.isSharing))
        if hasStory {
            options.append(ManyakOption(.report, label: StoryReportLabels.action, icon: .alertTriangle))
        }
        options.append(
            ManyakOption(.delete, label: ChatText.delete, icon: .delete, isDestructive: true, isDisabled: changesRoom)
        )
        return options
    }
}

/// 채팅 메뉴 시트 머리의 잔액 카드입니다. 내역과 충전 버튼을 두고 접근성 크기에서는 버튼을 잔액 아래로 내립니다.
struct ChatMenuCreditCard: View {
    @Environment(\.manyakTheme) private var theme

    /// 모르면 숫자 자리에 자리표시를 둡니다. 0으로 바꿔 보이지 않습니다.
    let balance: Int?
    let onChoose: (ChatMenuItem) -> Void

    var body: some View {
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
                    onChoose(.history)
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
                    // 다크의 AccentColor는 글자색보다 어두우므로 막대의 다른 아이콘과 같은 text 색을 직접 줍니다.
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
