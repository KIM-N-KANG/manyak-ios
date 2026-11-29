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
    case composer(ChatComposerIntent)
}

/// 입력 영역의 조작입니다. 글자 입력과 칸 변경은 `reduce`에서 반영하고 생성 중에는 바꾸지 않습니다.
public enum ChatComposerIntent: Sendable {
    case editBlock(id: Int, text: String)
    /// 일반 입력의 글자입니다. 상황 추가로 강조를 감싼 결과도 이것으로 보냅니다.
    case editPlain(String)
    case addBlock(ChatInputBlock.Kind)
    /// 일반 입력의 상황 추가를 눌렀습니다. 감싼 글자는 화면이 `editPlain`으로 보냅니다.
    case situationInserted
    /// 칸의 삭제 버튼입니다. 비어 있으면 바로 지우고 쓴 내용이 있으면 확인합니다.
    case removeBlock(id: Int)
    /// 삭제 확인입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirmBlockRemoval(id: Int)
    case cancelBlockRemoval
    /// 생성 중에 잠긴 입력을 눌렀습니다.
    case lockedInputTapped
}

public enum ChatRoomEvent: Sendable {
    case loadStarted
    case loaded(ChatDetail)
    case loadFailed
    case imageViewerChanged(URL?)
    case composer(ChatComposerEvent)
}

public enum ChatComposerEvent: Sendable {
    case blockEdited(id: Int, text: String)
    case plainEdited(String)
    case blockAdded(ChatInputBlock.Kind)
    case blockRemoved(id: Int)
    case blockRemovalRequested(id: Int?)
}

public enum ChatRoomEffect: Equatable, Sendable {
    /// 생성 중이라 입력을 받지 않는다고 짧게 알립니다. 반복해 누르면 직전 안내를 바꿉니다.
    case inputLocked
}

public struct ChatRoomState: Equatable, Sendable {
    /// 서버가 확정한 상세입니다. 진행 중 응답은 여기에 섞지 않습니다.
    public internal(set) var detail: ChatDetail?
    var loadFailed = false
    /// 열린 이미지 뷰어의 주소입니다. 라우트와 저장 상태에 넣지 않아 프로세스가 끝나면 다시 열리지 않습니다.
    var imageViewerURL: URL?
    /// 작성 중인 입력입니다. 방을 떠나면 사라집니다.
    public internal(set) var composer: ChatComposerDraft
    /// 생성과 이어받기 중입니다. 입력, 전송과 턴 조작을 잠그고 설정은 그대로 둡니다.
    public internal(set) var isGenerating = false
    /// 삭제를 확인 중인 칸입니다.
    var pendingBlockRemoval: Int?

    init(inputMode: ChatInputMode = .block) {
        composer = ChatComposerDraft(mode: inputMode)
    }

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
    private let preferences: any ChatDevicePreferences
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public init(
        chatId: String,
        details: any ChatDetailSource,
        preferences: any ChatDevicePreferences,
        analytics: any AnalyticsTracking
    ) {
        self.chatId = chatId
        self.details = details
        self.preferences = preferences
        self.analytics = analytics
        // 기기 설정은 진입할 때 한 번 읽고 그 뒤로는 화면 상태가 기준입니다.
        super.init(initialState: ChatRoomState(inputMode: preferences.inputMode))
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
        case .composer(let intent):
            await handleComposer(intent)
        }
    }

    private func handleComposer(_ intent: ChatComposerIntent) async {
        switch intent {
        case .editBlock(let id, let text):
            dispatch(.composer(.blockEdited(id: id, text: text)))
        case .editPlain(let text):
            dispatch(.composer(.plainEdited(text)))
        case .addBlock(let kind):
            await awaitDispatchedEvents()
            guard !state.isGenerating, state.composer.mode == .block, state.composer.canAddBlock else { return }
            analytics.track(.chatAddBlockButtonClicked(chatId: chatId, kind: kind))
            dispatch(.composer(.blockAdded(kind)))
        case .situationInserted:
            await awaitDispatchedEvents()
            guard !state.isGenerating else { return }
            analytics.track(.chatSituationInsertButtonClicked(chatId: chatId))
        case .removeBlock(let id):
            await awaitDispatchedEvents()
            guard !state.isGenerating, let block = state.composer.blocks.first(where: { $0.id == id }) else { return }
            if block.text.isBlank {
                removeBlock(block)
            } else {
                dispatch(.composer(.blockRemovalRequested(id: id)))
            }
        case .confirmBlockRemoval(let id):
            await awaitDispatchedEvents()
            dispatch(.composer(.blockRemovalRequested(id: nil)))
            if let block = state.composer.blocks.first(where: { $0.id == id }), !state.isGenerating {
                removeBlock(block)
            }
        case .cancelBlockRemoval:
            dispatch(.composer(.blockRemovalRequested(id: nil)))
        case .lockedInputTapped:
            emit(.inputLocked)
        }
    }

    private func removeBlock(_ block: ChatInputBlock) {
        analytics.track(.chatRemoveBlockButtonClicked(chatId: chatId, kind: block.kind))
        dispatch(.composer(.blockRemoved(id: block.id)))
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
        case .composer(let event):
            // 생성 중에는 화면이 입력을 잠그지만 잠금 전에 출발한 입력도 여기서 버립니다.
            guard !state.isGenerating else { return state }
            reduceComposer(&state, event)
        }
        return state
    }

    private nonisolated static func reduceComposer(_ state: inout ChatRoomState, _ event: ChatComposerEvent) {
        switch event {
        case .blockEdited(let id, let text): state.composer.updateBlock(id: id, text: text)
        case .plainEdited(let text): state.composer.updatePlain(text)
        case .blockAdded(let kind): state.composer.addBlock(kind)
        case .blockRemoved(let id): state.composer.removeBlock(id: id)
        case .blockRemovalRequested(let id): state.pendingBlockRemoval = id
        }
    }
}
