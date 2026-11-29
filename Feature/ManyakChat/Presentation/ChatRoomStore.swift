import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import Observation

public enum ChatRoomIntent: Sendable {
    /// 화면이 처음 보였습니다. 위에 쌓인 화면에서 돌아올 때는 다시 읽지 않습니다.
    case appeared
    /// 방 오류 상태의 다시 시도입니다.
    case retry
    /// 본문의 인물이나 장면 이미지입니다. 허용 주소를 통과하고 지금 상세에 있는 그림만 엽니다.
    case openImage(URL, isCharacter: Bool)
    case closeImageViewer
}

public enum ChatRoomEvent: Sendable {
    case loadStarted
    case loaded(ChatDetail)
    case loadFailed
    case imageViewerChanged(URL?)
}

public enum ChatRoomEffect: Equatable, Sendable {}

public struct ChatRoomState: Equatable, Sendable {
    /// 서버가 확정한 상세입니다. 진행 중 응답은 여기에 섞지 않습니다.
    public internal(set) var detail: ChatDetail?
    var loadFailed = false
    /// 열린 이미지 뷰어의 주소입니다. 라우트와 저장 상태에 넣지 않아 프로세스가 끝나면 다시 열리지 않습니다.
    var imageViewerURL: URL?

    var content: ChatRoomContent {
        if detail != nil { return .room }
        return loadFailed ? .failed : .loading
    }

    /// 헤더 제목입니다. 스토리가 지워졌거나 제목이 비면 "삭제된 스토리"로 대신합니다.
    var title: String? {
        guard let detail else { return nil }
        return detail.storyTitle ?? ChatText.deletedStory
    }

    /// 대화 영역에 그릴 항목입니다. AI 생성 안내, 프롤로그, 턴 순서입니다.
    var transcript: [ChatTranscriptItem] {
        guard let detail else { return [] }
        var items: [ChatTranscriptItem] = [.aiNotice]
        if !detail.prologue.isBlank { items.append(.prologue(detail.prologue)) }
        items += detail.turns.map(ChatTranscriptItem.turn)
        return items
    }
}

enum ChatRoomContent: Equatable {
    case loading
    case failed
    case room
}

/// 대화 영역의 항목 하나입니다. 스크롤 위치를 잡을 때 같은 항목을 같은 ID로 찾습니다.
enum ChatTranscriptItem: Equatable, Identifiable {
    case aiNotice
    case prologue(String)
    case turn(ChatTurn)

    var id: String {
        switch self {
        case .aiNotice: "notice"
        case .prologue: "prologue"
        case .turn(let turn): "turn-\(turn.id)"
        }
    }
}

/// 채팅방의 Store입니다. 확정 상세를 메모리에 둡니다.
///
/// 진입마다 새 Store가 상세를 새로 읽습니다. 프로세스가 끝나면 방을 다시 열지 않으므로 저장하지 않습니다.
@MainActor
public final class ChatRoomStore: MviStore<ChatRoomIntent, ChatRoomEvent, ChatRoomState, ChatRoomEffect> {
    private enum Work: Hashable {
        case load
    }

    public let chatId: String
    private let details: any ChatDetailSource
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public init(chatId: String, details: any ChatDetailSource, analytics: any AnalyticsTracking) {
        self.chatId = chatId
        self.details = details
        self.analytics = analytics
        super.init(initialState: ChatRoomState())
    }

    public override func handle(_ intent: ChatRoomIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.chatViewed(chatId: chatId))
            load()
        case .retry:
            await awaitDispatchedEvents()
            guard state.content == .failed, !isRunning(Work.load) else { return }
            analytics.track(.chatRetryButtonClicked(chatId: chatId))
            load()
        case .openImage(let url, let isCharacter):
            await awaitDispatchedEvents()
            guard ManyakImageURL.characterImage(url.absoluteString) != nil,
                state.detail?.contains(imageURL: url) == true
            else { return }
            // 인물 이미지만 셉니다. 장면 이미지는 뷰어만 엽니다.
            if isCharacter { analytics.track(.chatCharacterImageClicked(chatId: chatId)) }
            dispatch(.imageViewerChanged(url))
        case .closeImageViewer:
            dispatch(.imageViewerChanged(nil))
        }
    }

    private func load() {
        let details = details
        let analytics = analytics
        let chatId = chatId
        let started = launch(Work.load) { output throws(CancellationError) in
            switch try await details.chatDetail(id: chatId) {
            case .success(let detail):
                await output.send(.loaded(detail))
            case .failure:
                analytics.track(.chatLoadErrorShown(chatId: chatId))
                await output.send(.loadFailed)
            }
        }
        if started { dispatch(.loadStarted) }
    }

    public override nonisolated static func reduce(_ state: ChatRoomState, _ event: ChatRoomEvent) -> ChatRoomState {
        var state = state
        switch event {
        case .loadStarted:
            state.loadFailed = false
        case .loaded(let detail):
            state.loadFailed = false
            state.detail = detail
            // 새 상세에서 사라진 그림의 뷰어는 닫습니다.
            if let url = state.imageViewerURL, !detail.contains(imageURL: url) { state.imageViewerURL = nil }
        case .loadFailed:
            state.loadFailed = true
        case .imageViewerChanged(let url):
            state.imageViewerURL = url
        }
        return state
    }
}
