import Foundation
import LinkPresentation
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 헤더 더보기의 시스템 메뉴입니다. 잔액 묶음, 새 채팅과 공유와 신고, 삭제 순입니다.
///
/// 시스템 메뉴는 항목을 누르면 바로 닫히므로 요청 중인 항목은 진행 표시 대신 다시 누를 수 없게 둡니다.
struct ChatRoomMenu: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    /// 모르면 머리글 없이 둡니다. 0으로 바꿔 보이지 않습니다.
    let balance: Int?
    /// 참조 스토리가 있을 때만 새 채팅과 신고를 둡니다.
    let hasStory: Bool
    let menu: ChatMenuState
    let onIntent: (ChatMenuIntent) -> Void

    var body: some View {
        Menu {
            Section(balance.map { ChatText.creditBalance(Self.formatted($0)) } ?? "") {
                item(ChatText.creditHistory, icon: .form) { onIntent(.openHistory) }
                item(ChatText.creditCharge, icon: .add) { onIntent(.charge) }
            }
            Section {
                if hasStory {
                    item(ChatText.newChat, icon: .commentPlus) { onIntent(.newChat) }
                        .disabled(menu.isStartingNewChat)
                }
                item(ChatText.share, icon: .share) { onIntent(.share) }
                    .disabled(menu.isSharing)
                if hasStory {
                    item(StoryReportLabels.action, icon: .alertTriangle) { onIntent(.report) }
                }
            }
            Section {
                item(ChatText.delete, icon: .delete, role: .destructive) { onIntent(.delete) }
            }
        } label: {
            Image(ManyakIcon.moreHorizontal)
                .resizable()
                .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
        }
        .accessibilityLabel(ChatText.menu)
    }

    private func item(
        _ title: String,
        icon: ManyakIcon,
        role: ButtonRole? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label {
                Text(title)
            } icon: {
                Image(icon)
            }
        }
    }

    /// 문구가 한국어 하나뿐이라 기기 지역 설정과 관계없이 한국어 규칙으로 천 단위를 끊습니다.
    private static func formatted(_ amount: Int) -> String {
        amount.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR")))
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
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> UIViewController {
        UIViewController()
    }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        guard let message else {
            context.coordinator.presented = nil
            return
        }
        guard context.coordinator.presented == nil else { return }
        context.coordinator.presented = message
        let activity = UIActivityViewController(activityItems: [ChatShareItem(message)], applicationActivities: nil)
        activity.completionWithItemsHandler = { _, _, _, _ in onFinish() }
        // 갱신 중에는 띄울 수 없어 다음 차례로 미룹니다.
        DispatchQueue.main.async { host.present(activity, animated: true) }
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
