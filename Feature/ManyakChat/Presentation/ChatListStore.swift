import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakReport
import Observation

public enum ChatListIntent: Sendable {
    /// 화면이 보였습니다. 처음에는 골격을 깔고 읽고, 다른 화면에서 돌아오면 조용히 다시 읽습니다.
    case appeared
    case disappeared
    /// 앱이 백그라운드에서 돌아왔습니다. 보이는 동안이면 조용히 다시 읽습니다.
    case leftBackground
    case retry
    case pullToRefresh
    /// 카드가 유효 노출됐습니다. 같은 카드는 30초 안에 다시 세지 않습니다.
    case cardShown(chatId: String, position: Int)
    case open(chatId: String, position: Int)
    /// 더보기로 카드 옵션 시트를 열었습니다.
    case optionsOpened(chatId: String)
    case share(ChatSummary)
    /// 참조 스토리 신고 시트를 엽니다. 참조 스토리가 없으면 열지 않습니다.
    case openReport(ChatSummary)
    case report(StoryReportIntent)
    /// 삭제 확인 알림창을 엽니다.
    case requestDelete(ChatSummary)
    /// 알림창을 연 카드를 넘깁니다. 알림창이 닫히며 보내는 취소보다 늦게 처리돼도 그 카드를 지웁니다.
    case confirmDelete(ChatSummary)
    case cancelDelete
}

public enum ChatListEvent: Sendable {
    case loadStarted
    case loaded([ChatSummary], ChatListLoadMode)
    case loadFailed(ChatListLoadMode)
    case deleteConfirmationChanged(ChatSummary?)
    case deleteStarted(chatId: String)
    case deleteFinished(chatId: String, removed: Bool)
    case shareChanged(inProgress: Bool)
    case report(StoryReportEvent)
}

public enum ChatListEffect: Equatable, Sendable {
    case openChat(chatId: String)
    case refreshFailed
    case share(ChatShareMessage)
    case shareFailed
    case deleted
    case deleteFailed
}

/// 목록 조회의 종류입니다. 실패를 어떻게 알릴지가 다릅니다.
public enum ChatListLoadMode: Int, Comparable, Sendable {
    /// 화면 복귀와 변경 신호의 조회입니다. 실패는 알리지 않고 기존 목록을 둡니다.
    case silent
    /// 첫 조회와 다시 시도입니다. 목록이 없으면 골격을 깔고 실패는 오류 화면입니다.
    case blocking
    /// 당겨 새로고침입니다. 기존 목록을 두고 실패는 토스트입니다.
    case refresh

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum ChatListLoad: Equatable, Sendable {
    case idle
    case loading
    case failed
    case loaded
}

public struct ChatListState: Equatable, Sendable {
    public internal(set) var chats: [ChatSummary] = []
    public internal(set) var load: ChatListLoad = .idle
    /// 끝난 당겨 새로고침 수입니다. 새로고침 표시자는 이 값이 오를 때까지 둡니다.
    var finishedRefreshes = 0
    /// 삭제 확인 알림창을 연 카드입니다.
    public internal(set) var pendingDelete: ChatSummary?
    /// 삭제 요청 중인 카드입니다. 그 카드에만 진행 표시와 조작 잠금을 둡니다.
    public internal(set) var deletingChatId: String?
    public internal(set) var isSharing = false
    public internal(set) var report = StoryReportState()

    var content: ChatListContent {
        if !chats.isEmpty { return .list }
        switch load {
        case .idle, .loading: return .loading
        case .failed: return .failed
        case .loaded: return .empty
        }
    }
}

enum ChatListContent: Equatable {
    case loading
    case failed
    case empty
    case list
}

/// 채팅 탭 루트의 목록 Store입니다. 순서는 서버의 최근 활동순 그대로입니다.
@MainActor
public final class ChatListStore: MviStore<ChatListIntent, ChatListEvent, ChatListState, ChatListEffect> {
    enum Work: Hashable {
        case load
        case changes
        case share
        case delete
    }

    private let source: any ChatListSource
    private let listChanges: any ChatListChangeObserving
    let options: ChatListOptionServices
    let analytics: any AnalyticsTracking
    let report: StoryReportController
    private var hasAppeared = false
    private var isVisible = false
    /// 진행 중인 조회의 종류입니다. 새 조회가 이를 이어받아 앞 요청의 실패 안내와 새로고침 표시를 잃지 않습니다.
    private var inFlightMode: ChatListLoadMode = .silent
    private var impressions: AnalyticsImpressions

    public init(
        source: any ChatListSource,
        changes: any ChatListChangeObserving,
        options: ChatListOptionServices,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.source = source
        listChanges = changes
        self.options = options
        report = StoryReportController(source: .chatList, submitter: options.reports, analytics: analytics)
        self.analytics = analytics
        impressions = AnalyticsImpressions(clock: clock)
        super.init(initialState: ChatListState())
    }

    public override func handle(_ intent: ChatListIntent) async {
        switch intent {
        case .appeared:
            guard !isVisible else { return }
            isVisible = true
            if hasAppeared {
                load(.silent)
            } else {
                hasAppeared = true
                analytics.track(.chatListViewed)
                observeChanges()
                load(.blocking)
            }
        case .disappeared:
            isVisible = false
            // 목록을 떠난 뒤 늦게 끝난 발급이 다른 화면 위에 공유 시트를 띄우지 않게 합니다.
            if isRunning(Work.share) {
                cancel(Work.share)
                dispatch(.shareChanged(inProgress: false))
            }
        case .leftBackground:
            if isVisible { load(.silent) }
        case .retry:
            load(.blocking)
        case .pullToRefresh:
            load(.refresh)
        case .cardShown(let chatId, let position):
            guard impressions.shouldRecord(chatId) else { return }
            analytics.track(.chatListCardImpressed(chatId: chatId, position: position))
        case .open(let chatId, let position):
            analytics.track(.chatListCardClicked(chatId: chatId, position: position))
            emit(.openChat(chatId: chatId))
        case .optionsOpened, .share, .openReport, .report, .requestDelete, .confirmDelete, .cancelDelete:
            await handleOptions(intent)
        }
    }

    public override nonisolated static func reduce(_ state: ChatListState, _ event: ChatListEvent) -> ChatListState {
        var state = state
        switch event {
        case .loadStarted:
            state.load = .loading
        case .loaded(let chats, let mode):
            state.chats = chats
            state.load = .loaded
            if mode == .refresh { state.finishedRefreshes += 1 }
        case .loadFailed(let mode):
            if mode == .blocking && state.chats.isEmpty { state.load = .failed }
            if mode == .refresh { state.finishedRefreshes += 1 }
        case .deleteConfirmationChanged(let chat):
            state.pendingDelete = chat
        case .deleteStarted(let chatId):
            state.deletingChatId = chatId
        case .deleteFinished(let chatId, let removed):
            state.deletingChatId = nil
            if removed { state.chats.removeAll { $0.id == chatId } }
        case .shareChanged(let inProgress):
            state.isSharing = inProgress
        case .report(let event):
            state.report = state.report.reduced(event)
        }
        return state
    }

    /// 가려진 동안에도 변경 신호를 받아 돌아왔을 때 새 순서가 보이게 합니다.
    private func observeChanges() {
        let changes = listChanges.changes()
        launch(Work.changes) { [weak self] _ throws(CancellationError) in
            for await _ in changes {
                await self?.load(.silent)
            }
        }
    }

    /// 조회는 늘 하나만 둡니다. 새 요청이 앞 요청을 끊고 둘 중 더 알려야 하는 종류로 다시 읽습니다.
    func load(_ requested: ChatListLoadMode) {
        let mode = isRunning(Work.load) ? max(inFlightMode, requested) : requested
        inFlightMode = mode
        if mode == .blocking { dispatch(.loadStarted) }
        let source = source
        let analytics = analytics
        launch(Work.load, policy: .restart) { [weak self] output throws(CancellationError) in
            let result = try await source.myChats()
            // 결과 전달과 종류 해제를 메인 액터의 한 차례에 묶습니다. 결과를 이미 보낸 조회의 종류를 다음 조회가 이어받지 않습니다.
            await MainActor.run {
                guard !Task.isCancelled else { return }
                self?.inFlightMode = .silent
                switch result {
                case .success(let chats):
                    output.send(.loaded(chats, mode))
                case .failure:
                    output.send(.loadFailed(mode))
                    switch mode {
                    case .silent: break
                    case .blocking: analytics.track(.chatListLoadErrorShown)
                    case .refresh: output.emit(.refreshFailed)
                    }
                }
            }
        }
    }
}
