import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 채팅 탭 루트의 채팅 목록입니다. 탭 루트 헤더와 종 버튼은 앱이 붙입니다.
///
/// 카드의 더보기는 옵션 시트, 길게 누르기는 같은 항목의 컨텍스트 메뉴이고 카드를 왼쪽으로 밀면 삭제하기가 나옵니다.
public struct ChatListScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: ChatListStore
    /// 옵션 시트를 연 카드입니다.
    @State private var optionsTarget: ChatSummary?
    /// 발급해 공유 시트로 넘길 글입니다. 공유 시트가 닫히면 비웁니다.
    @State private var shareMessage: ChatShareMessage?
    private let now: () -> Date
    private let onOpenChat: (String) -> Void
    #if DEBUG
        @MainActor private static var debugOptionsUsed = false
    #endif

    public init(store: ChatListStore, now: @escaping () -> Date = Date.init, onOpenChat: @escaping (String) -> Void) {
        _store = State(wrappedValue: store)
        self.now = now
        self.onOpenChat = onOpenChat
    }

    public var body: some View {
        let state = store.state
        ChatListContentView(
            state: state,
            now: now(),
            actions: ChatListCardActions(
                open: { store.send(.open(chatId: $0.id, position: $1)) },
                shown: { store.send(.cardShown(chatId: $0.id, position: $1)) },
                options: { chat in
                    store.send(.optionsOpened(chatId: chat.id))
                    optionsTarget = chat
                },
                choose: { chat, option in store.send(option.intent(for: chat)) }
            ),
            onRetry: { store.send(.retry) },
            onRefresh: { [store] in await pullToRefresh(store) }
        )
        // 고른 항목은 시트가 다 닫힌 뒤 처리하므로 삭제 확인 알림창이나 신고 시트와 겹치지 않습니다.
        .manyakOptionsSheet(
            for: $optionsTarget,
            kind: ChatListText.cardKind,
            title: { $0.storyTitle ?? ChatText.deletedStory },
            options: {
                ChatListCardOption.options(
                    for: $0,
                    isSharing: store.state.isSharing,
                    isDeleting: store.state.deletingChatId != nil
                )
            },
            onChoose: { chat, option in store.send(option.intent(for: chat)) }
        )
        .manyakConfirmationAlert(
            ChatText.deleteTitle,
            isPresented: Binding(
                get: { store.state.pendingDelete != nil },
                set: { if !$0 { store.send(.cancelDelete) } }
            ),
            message: ChatText.deleteDescription,
            confirmLabel: ChatText.delete,
            isDestructive: true
        ) {
            store.state.pendingDelete.map { store.send(.confirmDelete($0)) }
        }
        .storyReportSheet(state.report) { store.send(.report($0)) }
        .background {
            ChatSharePresenter(message: shareMessage) { shareMessage = nil }
                .accessibilityHidden(true)
        }
        .manyakOnExternalEntry {
            shareMessage = nil
            store.send(.cancelDelete)
            store.send(.report(.dismissForExternalEntry))
        }
        .onAppear { store.send(.appeared) }
        .onDisappear { store.send(.disappeared) }
        #if DEBUG
            // `-chatListOptions <sheet|delete|deleting|report>`는 목록을 받은 뒤 `-chatListOptionsCard <순번>`(기본 0)
            // 카드의 옵션 시트를 열거나 옵션 항목을 누른 뒤의 화면을 엽니다.
            // `deleting`은 실제 삭제 요청을 보내므로 가짜 의존을 쓰는 `-debugPreview`에서만 받습니다.
            .onChange(of: store.state.load) { _, load in
                guard load == .loaded, !Self.debugOptionsUsed,
                    let mode = UserDefaults.standard.string(forKey: "chatListOptions"),
                    !store.state.chats.isEmpty
                else { return }
                Self.debugOptionsUsed = true
                let chats = store.state.chats
                let index = UserDefaults.standard.integer(forKey: "chatListOptionsCard")
                let chat = chats[min(max(index, 0), chats.count - 1)]
                switch mode {
                case "sheet": optionsTarget = chat
                case "delete": store.send(.requestDelete(chat))
                case "deleting" where UserDefaults.standard.string(forKey: "debugPreview") != nil:
                    store.send(.confirmDelete(chat))
                case "report": store.send(.openReport(chat))
                default: break
                }
            }
        #endif
        .task {
            for await effect in store.effects() {
                switch effect {
                case .openChat(let chatId): onOpenChat(chatId)
                case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                case .share(let message): shareMessage = message
                case .shareFailed: toast?.show(ChatText.shareFailed, length: .short)
                case .deleted: toast?.show(ChatText.deleted, length: .short)
                case .deleteFailed: toast?.show(ChatText.deleteFailed, length: .short)
                }
            }
        }
    }
}

/// 카드 옵션 시트와 컨텍스트 메뉴의 항목입니다. 공유, 신고(참조 스토리가 있을 때), 삭제 순입니다.
enum ChatListCardOption: Hashable {
    case share
    case report
    case delete

    func intent(for chat: ChatSummary) -> ChatListIntent {
        switch self {
        case .share: .share(chat)
        case .report: .openReport(chat)
        case .delete: .requestDelete(chat)
        }
    }

    var label: String {
        switch self {
        case .share: ChatText.share
        case .report: StoryReportLabels.action
        case .delete: ChatText.delete
        }
    }

    var icon: ManyakIcon {
        switch self {
        case .share: .share
        case .report: .alertTriangle
        case .delete: .delete
        }
    }

    static func items(for chat: ChatSummary) -> [Self] {
        chat.hasStory ? [.share, .report, .delete] : [.share, .delete]
    }

    /// 공유를 발급하는 중에는 공유를, 어느 카드든 지우는 중에는 삭제를 비활성으로 둡니다.
    static func options(for chat: ChatSummary, isSharing: Bool, isDeleting: Bool) -> [ManyakOption<Self>] {
        items(for: chat).map { item in
            ManyakOption(
                item,
                label: item.label,
                icon: item.icon,
                isDestructive: item == .delete,
                isDisabled: item.isDisabled(isSharing: isSharing, isDeleting: isDeleting)
            )
        }
    }

    func isDisabled(isSharing: Bool, isDeleting: Bool) -> Bool {
        switch self {
        case .share: isSharing
        case .report: false
        case .delete: isDeleting
        }
    }
}

/// 카드가 Store로 보내는 조작입니다. 위치는 0부터입니다.
struct ChatListCardActions {
    let open: (ChatSummary, Int) -> Void
    let shown: (ChatSummary, Int) -> Void
    let options: (ChatSummary) -> Void
    let choose: (ChatSummary, ChatListCardOption) -> Void
}

/// 새로고침 표시자는 이번 새로고침이 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: ChatListStore) async {
    let finished = store.state.finishedRefreshes
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.finishedRefreshes > finished }) where done {
        return
    }
}

/// 상태만으로 그리는 목록 본문입니다.
struct ChatListContentView: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: ChatListState
    let now: Date
    let actions: ChatListCardActions
    let onRetry: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        Group {
            switch state.content {
            case .loading:
                ChatListSkeleton()
            case .failed:
                ManyakLoadFailedView(message: ChatText.loadError, retryTitle: ChatText.retry, onRetry: onRetry)
            case .empty:
                ManyakContentUnavailableView(ChatListText.empty)
            case .list:
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private var list: some View {
        List {
            ForEach(Array(state.chats.enumerated()), id: \.element.id) { position, chat in
                let isDeleting = state.deletingChatId == chat.id
                let anyDeleting = state.deletingChatId != nil
                ChatListCard(
                    chat: chat,
                    now: now,
                    isDeleting: isDeleting,
                    onTap: { actions.open(chat, position) },
                    onOptions: { actions.options(chat) }
                )
                .manyakImpression(id: chat.id) { actions.shown(chat, position) }
                // 지우는 중인 카드는 길게 눌러도 메뉴를 열지 않습니다.
                .contextMenu {
                    ForEach(isDeleting ? [] : ChatListCardOption.items(for: chat), id: \.self) { item in
                        let button = Button(role: item == .delete ? .destructive : nil) {
                            actions.choose(chat, item)
                        } label: {
                            Label {
                                Text(item.label)
                            } icon: {
                                Image(item.icon)
                            }
                        }
                        .disabled(item.isDisabled(isSharing: state.isSharing, isDeleting: anyDeleting))
                        if item == .delete { Section { button } } else { button }
                    }
                }
                // 길게 누른 메뉴의 아이콘이 앱 강조색(초록)으로 칠해지지 않게 글자색을 줍니다.
                .tint(theme.colors.text)
                // 확인 알림창을 거치므로 끝까지 밀어 바로 지우지 않습니다. 파괴 역할을 주면 확인 전에 행이 사라져 보입니다.
                // 한 번에 한 카드만 지우므로 지우는 동안에는 밀어도 반응하지 않습니다.
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if !anyDeleting {
                        Button {
                            actions.choose(chat, .delete)
                        } label: {
                            Label {
                                Text(ChatText.delete)
                            } icon: {
                                Image(ManyakIcon.delete)
                            }
                        }
                        .tint(theme.colors.backgroundDangerBold)
                    }
                }
                // 카드 사이는 위아래 여백으로만 나눕니다.
                .manyakFeedRow(separator: .hidden)
            }
        }
        .manyakFeedList()
        .contentMargins(.bottom, theme.spacing.compact, for: .scrollContent)
        // 서버 순서가 바뀌면 카드가 새 자리로 옮겨 갑니다. 동작 줄이기에서는 옮기지 않고 바꿉니다.
        .animation(reduceMotion ? nil : .default, value: state.chats.map(\.id))
        .manyakRefreshable(action: onRefresh)
    }
}

/// 표지, 스토리 제목, 마지막 장면과 턴 수, 활동 시각입니다. 카드 전체가 채팅방으로 가고 제목 줄 끝에 더보기가 있습니다.
/// 삭제 중에는 더보기 자리에 진행 표시를 두고 카드 조작을 잠급니다.
struct ChatListCard: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let chat: ChatSummary
    let now: Date
    let isDeleting: Bool
    let onTap: () -> Void
    let onOptions: () -> Void

    var body: some View {
        // 접근성 글자 크기에서는 제목과 미리보기를 줄이지 않고 카드를 늘립니다.
        let lineLimit = dynamicTypeSize.isAccessibilitySize ? nil : 1
        // 기본 스타일이라 시스템 목록이 행 전체의 눌림을 줍니다.
        Button(action: onTap) {
            ChatListCardLayout {
                ChatListCover(url: chat.thumbnailURL)
            } top: {
                HStack(alignment: .top, spacing: theme.spacing.compact) {
                    Text(chat.storyTitle ?? ChatText.deletedStory)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(chat.storyTitle == nil ? theme.colors.textSubtlest : theme.colors.text)
                        .lineLimit(lineLimit)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // 제목 줄 끝의 더보기 자리를 글자 크기에 맞춰 비웁니다.
                    ChatListMoreIcon().hidden()
                }
                Text(chat.lastStoryPreview ?? ChatListText.emptyPreview)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(chat.lastStoryPreview == nil ? theme.colors.textSubtlest : theme.colors.textSubtle)
                    .lineLimit(lineLimit)
            } meta: {
                let turns = chat.turnCount.formatted(.number)
                ChatListMetaChip(icon: .commentDots, text: turns, accessibilityText: ChatListText.turnCount(turns))
                if let updatedAt = chat.updatedAt {
                    let time = ManyakRelativeTime(at: updatedAt, now: now).text
                    ChatListMetaChip(icon: .calendar, text: time, accessibilityText: ChatListText.updatedAt(time))
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .overlay(alignment: .topTrailing) {
            Group {
                if isDeleting {
                    ManyakProgressView()
                        .accessibilityLabel(ChatText.deleting)
                        .manyakAppearsAfterDelay()
                } else {
                    Button(action: onOptions) {
                        ChatListMoreIcon()
                            .foregroundStyle(theme.colors.textSubtle)
                            // 보이는 틀은 그대로 두고 누르는 영역만 44pt로 넓힙니다.
                            .contentShape(.rect.inset(by: -(theme.sizes.minimumTouchTarget - theme.sizes.icon) / 2))
                    }
                    // 기본 모양이면 목록이 행의 빈 곳 누르기를 이 버튼으로 보냅니다. 아이콘 자리만 받게 합니다.
                    .buttonStyle(.borderless)
                    .accessibilityLabel(ChatListText.cardOptions)
                }
            }
            .padding(.top, theme.spacing.hairline)
        }
        .disabled(isDeleting)
    }
}

/// 표지 옆 글 영역입니다. 글 영역은 표지 높이를 최소로 잡고 메타 줄을 아래 끝에 둡니다. 큰 글자에서는 표지보다 길어집니다.
struct ChatListCardLayout<Cover: View, Top: View, Meta: View>: View {
    @Environment(\.manyakTheme) private var theme

    @ViewBuilder let cover: Cover
    @ViewBuilder let top: Top
    @ViewBuilder let meta: Meta

    var body: some View {
        let coverWidth = theme.sizes.chatListCoverWidth
        HStack(alignment: .top, spacing: theme.spacing.gutter) {
            cover
                .frame(width: coverWidth, height: coverWidth * 4 / 3)
                .clipShape(theme.shapes.thumbnail)
                .overlay {
                    theme.shapes.thumbnail.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: theme.spacing.inline) { top }
                Spacer(minLength: theme.spacing.compact)
                HStack(spacing: theme.spacing.compact) { meta }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.vertical, theme.spacing.hairline)
            .frame(maxWidth: .infinity, minHeight: coverWidth * 4 / 3, alignment: .topLeading)
        }
    }
}

/// 카드 더보기 아이콘입니다. 제목 글자 크기를 따라 커집니다.
private struct ChatListMoreIcon: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        Image(ManyakIcon.more)
            .resizable()
            .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLargeStrong)
    }
}

/// 원격 표지입니다. 없거나 불러오기 전에는 기본 심벌을 둡니다.
private struct ChatListCover: View {
    let url: URL?
    /// 불러온 표지 아래에는 기본 심벌을 남기지 않습니다. 삭제 중 카드의 흐림은 겹친 그림마다 따로 적용돼 아래 심벌이 비칩니다.
    @State private var loadedURL: URL?

    var body: some View {
        ZStack {
            if url == nil || loadedURL != url { ManyakStoryCoverPlaceholder() }
            if let url { ManyakRemoteImage(url: url, onLoad: { _ in loadedURL = url }) }
        }
    }
}

/// 아이콘과 짧은 값 하나입니다.
private struct ChatListMetaChip: View {
    @Environment(\.manyakTheme) private var theme

    let icon: ManyakIcon
    let text: String
    let accessibilityText: String

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            Image(icon)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodySmall)
            Text(text)
                .manyakTextStyle(theme.typography.bodySmall)
        }
        .foregroundStyle(theme.colors.textSubtle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

/// 실제 카드와 같은 배치의 골격입니다.
private struct ChatListSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        // 골격이 화면보다 길어도 헤더 아래에서 시작하도록 스크롤 안에 둡니다.
        ScrollView {
            ManyakSkeleton {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { _ in
                        ChatListCardLayout {
                            ManyakSkeletonBlock(shape: theme.shapes.thumbnail)
                        } top: {
                            // 제목 줄은 미리보기 줄보다 표지 폭만큼 짧게 둡니다.
                            ManyakSkeletonBlock().frame(height: theme.sizes.iconTiny)
                                .padding(.trailing, theme.sizes.chatListCoverWidth)
                            ManyakSkeletonBlock().frame(height: theme.sizes.iconTiny)
                        } meta: {
                            ManyakSkeletonBlock().frame(
                                width: theme.sizes.chatListCoverWidth,
                                height: theme.sizes.iconTiny
                            )
                        }
                        .padding(.horizontal, theme.spacing.gutter)
                        .padding(.vertical, theme.spacing.component)
                    }
                }
            }
        }
        .scrollDisabled(true)
        .accessibilityElement()
        .accessibilityLabel(ChatListText.loading)
    }
}
