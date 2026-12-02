import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation

public enum StoryDetailIntent: Sendable {
    /// 화면이 숨김에서 보임으로 바뀌었습니다. 처음에는 골격과 함께 읽고 위에 쌓인 화면에서 돌아오면 조용히 다시 읽습니다.
    case appeared
    case retry
    case selectStartSetting(id: String)
    case openThumbnail
    /// 인물 카드 이미지나 상황 설명 속 이미지입니다. 허용 주소를 통과하고 이 상세에 있는 그림만 엽니다.
    case openImage(URL)
    case closeImageViewer
    /// 소유자가 아닌 스토리의 좋아요 누르기입니다. 요청 중과 응답 뒤 0.5초 동안 다시 누르면 무시합니다.
    case toggleLike
    case openOptions
    /// 항목을 고르지 않고 옵션 시트를 끌어 닫았습니다.
    case dismissOptions
    /// 옵션 시트의 항목입니다. 시트가 다 닫힌 뒤 동작해 다음 시트나 알림창과 겹치지 않습니다.
    case chooseOption(StoryDetailOption)
    /// 옵션 시트가 다 닫혔습니다. 화면이 보냅니다.
    case optionsDismissed
    case cancelDelete
    case confirmDelete
    case report(StoryReportIntent)
    /// 하단의 새 채팅 시작하기입니다. 바로 만들지 않고 시작 시트를 엽니다.
    case openStartSheet
    case closeStartSheet
    /// 시작 시트의 행을 펼치거나 접습니다. 한 번에 한 행만 펼칩니다.
    case toggleSheetRow(StoryStartSheetRow)
    /// 주인공을 고릅니다. `nil`은 스토리 기본 주인공입니다.
    case selectPersona(String?)
    case createPersona
    /// 시작 시트의 채팅 시작하기입니다. 연타해도 채팅은 하나만 만듭니다.
    case startChat
    /// 앱 열기 링크나 푸시가 다른 화면을 엽니다. 열린 시트, 알림창과 이미지 뷰어를 이탈 확인 없이 닫습니다.
    case dismissForExternalEntry
}

public enum StoryStartSheetRow: Equatable, Sendable {
    case persona
    case startSetting
}

public enum StoryDetailOption: Equatable, Sendable {
    case edit
    case report
    case delete
}

public enum StoryDetailEvent: Sendable {
    /// 좋아요 값과 요청 중 잠금을 한 번에 바꿔 둘 중 하나만 바뀐 상태가 보이지 않게 합니다.
    case likeChanged((isLiked: Bool, likeCount: Int), isRequesting: Bool)
    case likeRequestChanged(Bool)
    case optionsChanged(Bool)
    case pendingOptionChanged(StoryDetailOption?)
    case deleteConfirmChanged(Bool)
    case deletingChanged(Bool)
    /// 삭제가 실패했습니다. 확인창과 삭제 중 상태를 한 번에 닫아 그 사이에 확인창이 다시 뜨지 않게 합니다.
    case deleteFailed
    case dismissedForExternalEntry
    case personasChanged([Persona], createdPersonaId: String?)
    case personaPicked(String?)
    case startSheetChanged(Bool)
    case sheetRowToggled(StoryStartSheetRow?)
    case startingChatChanged(Bool)
    case report(StoryReportEvent)
    case loadStarted
    case loaded(StoryDetail)
    case loadFailed(StoryDetailLoadError)
    case startSettingSelected(id: String)
    case imageViewerChanged(URL?)
}

public enum StoryDetailEffect: Equatable, Sendable {
    case likeFailed
    case openEdit(storyId: String)
    /// 삭제했습니다. 화면은 알리고 제작 탭 루트로 갑니다.
    case deleted
    case deleteFailed
    case openChat(chatId: String)
    case openPersonaCreate
    case personaLimitReached
    case chatStartFailed
}

public enum StoryDetailLoadError: Equatable, Sendable {
    /// 없거나 읽을 수 없는 스토리입니다. 다시 시도를 두지 않습니다.
    case notFound
    case general
}

public struct StoryDetailState: Equatable, Sendable {
    public internal(set) var detail: StoryDetail?
    var loadError: StoryDetailLoadError?
    var isLoading = false
    var selectedStartSettingId: String?
    /// 열린 이미지 뷰어의 주소입니다. 저장소와 라우트에 넣지 않아 프로세스가 끝나면 다시 열리지 않습니다.
    var imageViewerURL: URL?
    var isTogglingLike = false
    var isOptionsPresented = false
    /// 옵션 시트가 닫히면 할 일입니다.
    var pendingOption: StoryDetailOption?
    var isDeleteConfirmPresented = false
    var isDeleting = false
    public internal(set) var report = StoryReportState()
    /// 내 페르소나(응답 순서)입니다. 받지 못했으면 비어 있고 기본 주인공만 고를 수 있습니다.
    var personas: [Persona] = []
    /// 직접 고른 주인공입니다. `nil`은 기본 주인공입니다.
    var pickedPersonaId: String?
    /// 이 상세에서 만든 새 페르소나입니다. 돌아오면 미리 고릅니다.
    var createdPersonaId: String?
    var isStartSheetPresented = false
    var expandedSheetRow: StoryStartSheetRow?
    /// 채팅 생성 중입니다. 성공하면 채팅방에서 돌아올 때 풉니다.
    var isStartingChat = false

    /// 고른 주인공입니다. 목록에 없으면(지운 페르소나) 기본 주인공입니다.
    var selectedPersona: Persona? {
        let id = createdPersonaId ?? pickedPersonaId
        return personas.first { $0.id == id }
    }

    /// 내가 만든 스토리에는 좋아요를 두지 않습니다. 소유는 서버의 `isOwner`로만 정합니다.
    var canLike: Bool {
        detail.map { !$0.isOwner } ?? false
    }

    var selectedStartSetting: StoryDetail.StartSetting? {
        detail?.startSettings.first { $0.id == selectedStartSettingId }
    }

    var content: StoryDetailContent {
        if detail != nil { return .detail }
        switch loadError {
        case .notFound: return .notFound
        case .general: return .failed
        case nil: return .loading
        }
    }
}

enum StoryDetailContent: Equatable {
    case loading
    case notFound
    case failed
    case detail
}

/// 스토리 상세의 Store입니다. 상세, 고른 시작 상황과 이미지 뷰어 주소를 메모리에 둡니다.
///
/// 상세 위에 쌓은 화면(채팅방, 페르소나 생성, 수정)에서 돌아오면 턴 수와 엔딩 이력이 바뀌었을 수 있어 다시 읽습니다.
/// 그릴 본문이 이미 있으면 골격과 실패 화면을 띄우지 않고 실패도 알리지 않습니다.
@MainActor
public final class StoryDetailStore: MviStore<StoryDetailIntent, StoryDetailEvent, StoryDetailState, StoryDetailEffect>
{
    private enum Work: Hashable {
        case load
        case like
        case delete
        case personas
        case refreshPersonas
        case startChat
    }

    /// 좋아요 응답 뒤 다시 누르기를 막는 시간입니다.
    static let likeCooldown = Duration.milliseconds(500)

    private let storyId: String
    private let details: any StoryDetailSource
    private let likes: any StoryLiking
    private let deletion: any StoryDeletion
    private let report: StoryReportController
    private let personas: any PersonaAccess
    private let chats: any ChatStarter
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private var hasAppeared = false
    /// 시트에서 페르소나 생성으로 떠났습니다. 다음에 보일 때 시트를 한 번 다시 엽니다.
    private var reopensSheetOnReturn = false

    public convenience init(
        storyId: String,
        details: any StoryDetailSource,
        likes: any StoryLiking,
        deletion: any StoryDeletion,
        reports: StoryReportSubmitter,
        personas: any PersonaAccess,
        chats: any ChatStarter,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            storyId: storyId,
            details: details,
            likes: likes,
            deletion: deletion,
            report: StoryReportController(source: .storyDetail, submitter: reports, analytics: analytics),
            personas: personas,
            chats: chats,
            analytics: analytics,
            clock: clock
        )
    }

    init(
        storyId: String,
        details: any StoryDetailSource,
        likes: any StoryLiking,
        deletion: any StoryDeletion,
        report: StoryReportController,
        personas: any PersonaAccess,
        chats: any ChatStarter,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.storyId = storyId
        self.details = details
        self.likes = likes
        self.deletion = deletion
        self.report = report
        self.personas = personas
        self.chats = chats
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: StoryDetailState())
    }

    public override func handle(_ intent: StoryDetailIntent) async {
        switch intent {
        case .toggleLike:
            await toggleLike()
        case .openOptions, .dismissOptions, .chooseOption, .optionsDismissed, .cancelDelete, .confirmDelete:
            await handleOptions(intent)
        case .openStartSheet, .closeStartSheet, .toggleSheetRow, .selectPersona, .createPersona, .startChat:
            await handleChatStart(intent)
        case .report(let intent):
            // 제출은 보낼 내용을 state로 정하므로 앞 입력의 반영을 기다립니다.
            await awaitDispatchedEvents()
            report.handle(intent, state: state.report, store: self) { .report($0) }
        case .dismissForExternalEntry:
            // 생성 중이면 결과를 기다리지 않습니다. 외부 진입이 연 화면 위에 채팅방이 쌓이지 않게 합니다.
            cancel(Work.startChat)
            dispatch(.dismissedForExternalEntry)
            report.handle(.dismissForExternalEntry, state: state.report, store: self) { .report($0) }
        default:
            await handleViewing(intent)
        }
    }

    private func handleViewing(_ intent: StoryDetailIntent) async {
        switch intent {
        case .appeared:
            if !hasAppeared {
                hasAppeared = true
                analytics.track(.storyDetailViewed(storyId: storyId))
                observePersonas()
            }
            returned()
            // 좋아요 요청 중의 복귀는 낙관 반영을 덮지 않도록 다시 읽지 않습니다.
            guard !isRunning(Work.like) else { return }
            await awaitDispatchedEvents()
            load(showsProgress: state.detail == nil)
        case .retry:
            await awaitDispatchedEvents()
            guard state.loadError == .general, !isRunning(Work.load) else { return }
            load(showsProgress: true)
        case .selectStartSetting(let id):
            await awaitDispatchedEvents()
            guard state.selectedStartSettingId != id,
                state.detail?.startSettings.contains(where: { $0.id == id }) == true
            else { return }
            analytics.track(.storyDetailStartSettingSelected(storyId: storyId, startSettingId: id))
            dispatch(.startSettingSelected(id: id))
            dispatch(.sheetRowToggled(nil))
        case .openThumbnail:
            await awaitDispatchedEvents()
            guard let url = state.detail?.coverURL else { return }
            analytics.track(.storyDetailThumbnailClicked(storyId: storyId))
            dispatch(.imageViewerChanged(url))
        case .openImage(let url):
            await awaitDispatchedEvents()
            guard let detail = state.detail, ManyakImageURL.characterImage(url.absoluteString) != nil,
                detail.contains(imageURL: url)
            else { return }
            // 주변 인물의 그림일 때만 셉니다. 상황 설명 속 장면 그림은 열기만 합니다.
            if detail.characterImageURLs.contains(url) {
                analytics.track(.storyDetailCharacterImageClicked(storyId: storyId))
            }
            dispatch(.imageViewerChanged(url))
        case .closeImageViewer:
            dispatch(.imageViewerChanged(nil))
        default:
            break
        }
    }

    /// 보일 때마다 채팅 시작 잠금을 풀고 페르소나를 다시 읽습니다. 성공 직후가 아니라 돌아왔을 때 풀어야
    /// 채팅방으로 넘어가는 동안 버튼이 되살아나지 않습니다.
    private func returned() {
        if !isRunning(Work.startChat) { dispatch(.startingChatChanged(false)) }
        if reopensSheetOnReturn {
            reopensSheetOnReturn = false
            dispatch(.startSheetChanged(true))
        }
        let personas = personas
        // 실패는 알리지 않습니다. 못 받으면 기본 주인공으로 시작할 수 있습니다.
        launch(Work.refreshPersonas) { _ throws(CancellationError) in
            _ = try await personas.refreshPersonas()
        }
    }

    /// 페르소나 목록과 이 상세에서 만든 페르소나를 따라갑니다. 다른 스토리에서 만든 것은 미리 고르지 않습니다.
    private func observePersonas() {
        let personas = personas
        let storyId = storyId
        let inputs = Observations {
            (personas.personas ?? [], personas.createdPersona.flatMap { $0.storyId == storyId ? $0.personaId : nil })
        }
        launch(Work.personas) { output throws(CancellationError) in
            for await (list, createdId) in inputs {
                await output.send(.personasChanged(list, createdPersonaId: createdId))
            }
        }
    }

    private func handleChatStart(_ intent: StoryDetailIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .openStartSheet:
            guard state.detail != nil, !state.isStartingChat else { return }
            dispatch(.sheetRowToggled(nil))
            dispatch(.startSheetChanged(true))
        case .closeStartSheet:
            // 생성 중에는 닫지 않습니다.
            guard !isRunning(Work.startChat) else { return }
            dispatch(.startSheetChanged(false))
        case .toggleSheetRow(let row):
            dispatch(.sheetRowToggled(state.expandedSheetRow == row ? nil : row))
        case .selectPersona(let id):
            dispatch(.sheetRowToggled(nil))
            guard state.selectedPersona?.id != id else { return }
            analytics.track(.storyDetailPersonaSelected(storyId: storyId, personaId: id))
            dispatch(.personaPicked(id))
            // 직접 고르면 이 상세에서 만든 페르소나의 미리 고르기를 버립니다. 다른 상세의 것은 둡니다.
            consumeOwnCreatedPersona()
        case .createPersona:
            analytics.track(.storyDetailPersonaCreateButtonClicked(storyId: storyId))
            guard state.personas.count < Persona.maxCount else {
                emit(.personaLimitReached)
                return
            }
            // 생성 화면 위에 시트가 남지 않게 먼저 닫고 돌아오면 다시 엽니다.
            if state.isStartSheetPresented {
                reopensSheetOnReturn = true
                dispatch(.startSheetChanged(false))
            }
            emit(.openPersonaCreate)
        case .startChat:
            startChat()
        default:
            break
        }
    }

    private func consumeOwnCreatedPersona() {
        if personas.createdPersona?.storyId == storyId { personas.consumeCreatedPersona() }
    }

    private func startChat() {
        guard !isRunning(Work.startChat), let detail = state.detail else { return }
        let personaId = state.selectedPersona?.id
        // 고른 값을 직접 고른 것으로 굳혀 채팅방에서 돌아와도 같은 주인공이 보이게 합니다.
        dispatch(.personaPicked(personaId))
        consumeOwnCreatedPersona()
        analytics.track(.storyDetailChatStartButtonClicked(storyId: storyId, personaId: personaId))
        let chats = chats
        let storyId = detail.id
        let startSettingId = state.selectedStartSettingId
        let started = launch(Work.startChat) { output throws(CancellationError) in
            switch try await chats.startChat(storyId: storyId, startSettingId: startSettingId, personaId: personaId) {
            case .success(let chatId):
                // 채팅방이 올라오는 동안 시트가 그 위에 남지 않게 먼저 걷습니다. 잠금은 돌아올 때 풉니다.
                await output.send(.startSheetChanged(false))
                await output.emit(.openChat(chatId: chatId))
            case .failure:
                await output.send(.startingChatChanged(false))
                await output.emit(.chatStartFailed)
            }
        }
        if started { dispatch(.startingChatChanged(true)) }
    }

    private func toggleLike() async {
        guard !isRunning(Work.like) else { return }
        await awaitDispatchedEvents()
        guard state.canLike, let detail = state.detail else { return }
        let previous = (isLiked: detail.isLiked, likeCount: detail.likeCount)
        let next = (isLiked: !detail.isLiked, likeCount: max(0, detail.likeCount + (detail.isLiked ? -1 : 1)))
        // 진행 중인 다시 읽기가 응답 전 값으로 낙관 반영을 덮지 않게 멈춥니다.
        cancel(Work.load)
        let likes = likes
        let clock = clock
        let storyId = storyId
        let started = launch(Work.like) { output throws(CancellationError) in
            if case .failure = try await likes.setLiked(next.isLiked, storyId: storyId) {
                await output.send(.likeChanged(previous, isRequesting: false))
                await output.emit(.likeFailed)
            }
            await output.send(.likeRequestChanged(false))
            // 응답 뒤에도 잠깐 작업을 남겨 그동안 온 누르기를 버립니다.
            try await clock.sleep(for: Self.likeCooldown)
        }
        if started { dispatch(.likeChanged(next, isRequesting: true)) }
    }

    private func handleOptions(_ intent: StoryDetailIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .openOptions:
            guard state.detail != nil, !state.isDeleting else { return }
            dispatch(.optionsChanged(true))
        case .dismissOptions:
            dispatch(.optionsChanged(false))
        case .chooseOption(let option):
            dispatch(.pendingOptionChanged(option))
            dispatch(.optionsChanged(false))
        case .optionsDismissed:
            guard let option = state.pendingOption else { return }
            dispatch(.pendingOptionChanged(nil))
            perform(option)
        case .cancelDelete:
            if !state.isDeleting { dispatch(.deleteConfirmChanged(false)) }
        case .confirmDelete:
            delete()
        default:
            break
        }
    }

    private func perform(_ option: StoryDetailOption) {
        guard let detail = state.detail else { return }
        switch option {
        case .edit:
            guard detail.isOwner else { return }
            emit(.openEdit(storyId: storyId))
        case .report:
            report.handle(.open(storyId: detail.id), state: state.report, store: self) { .report($0) }
        case .delete:
            guard detail.isOwner else { return }
            dispatch(.deleteConfirmChanged(true))
        }
    }

    private func delete() {
        guard state.detail?.isOwner == true else { return }
        let deletion = deletion
        let analytics = analytics
        let storyId = storyId
        let started = launch(Work.delete) { output throws(CancellationError) in
            switch try await deletion.deleteStory(id: storyId) {
            case .success:
                analytics.track(.storyDetailStoryDeleted(storyId: storyId))
                // 화면이 곧 사라지므로 삭제 중 상태를 풀지 않아 본문이 잠깐 되살아나지 않게 합니다.
                await output.emit(.deleted)
            case .failure:
                await output.send(.deleteFailed)
                await output.emit(.deleteFailed)
            }
        }
        if started { dispatch(.deletingChanged(true)) }
    }

    public override nonisolated static func reduce(
        _ state: StoryDetailState,
        _ event: StoryDetailEvent
    ) -> StoryDetailState {
        var state = state
        switch event {
        case .loadStarted:
            state.isLoading = true
            state.loadError = nil
        case .loaded(let detail):
            state.isLoading = false
            state.loadError = nil
            state.detail = detail
            // 갱신 전에 고른 시작 상황이 아직 있으면 두고, 사라졌거나 처음이면 첫 시작 상황을 고릅니다.
            if !detail.startSettings.contains(where: { $0.id == state.selectedStartSettingId }) {
                state.selectedStartSettingId = detail.startSettings.first?.id
            }
            // 다시 읽은 상세에서 열린 그림이 사라졌으면 뷰어를 닫습니다.
            if let url = state.imageViewerURL, !detail.contains(imageURL: url) {
                state.imageViewerURL = nil
            }
        case .loadFailed(let error):
            state.isLoading = false
            state.detail = nil
            state.loadError = error
            state.imageViewerURL = nil
        case .startSettingSelected(let id):
            state.selectedStartSettingId = id
        case .imageViewerChanged(let url):
            state.imageViewerURL = url
        default:
            state = reduceActions(state, event)
        }
        return state
    }

    private nonisolated static func reduceActions(
        _ state: StoryDetailState,
        _ event: StoryDetailEvent
    ) -> StoryDetailState {
        var state = state
        switch event {
        case .likeChanged(let like, let isRequesting):
            state.detail = state.detail?.withLike(isLiked: like.isLiked, likeCount: like.likeCount)
            state.isTogglingLike = isRequesting
        case .likeRequestChanged(let isRequesting):
            state.isTogglingLike = isRequesting
        case .optionsChanged(let isPresented):
            state.isOptionsPresented = isPresented
        case .pendingOptionChanged(let option):
            state.pendingOption = option
        case .deleteConfirmChanged(let isPresented):
            state.isDeleteConfirmPresented = isPresented
        case .deletingChanged(let isDeleting):
            state.isDeleting = isDeleting
        case .deleteFailed:
            state.isDeleteConfirmPresented = false
            state.isDeleting = false
        case .dismissedForExternalEntry:
            state.isOptionsPresented = false
            state.isStartSheetPresented = false
            state.expandedSheetRow = nil
            state.isStartingChat = false
            state.pendingOption = nil
            state.imageViewerURL = nil
            // 보낸 삭제는 끝까지 기다립니다. 확인만 띄운 상태면 닫습니다.
            if !state.isDeleting { state.isDeleteConfirmPresented = false }
        case .report(let event):
            state.report = state.report.reduced(event)
        default:
            state = reduceChatStart(state, event)
        }
        return state
    }

    private nonisolated static func reduceChatStart(
        _ state: StoryDetailState,
        _ event: StoryDetailEvent
    ) -> StoryDetailState {
        var state = state
        switch event {
        case .personasChanged(let list, let createdId):
            state.personas = list
            state.createdPersonaId = createdId
        case .personaPicked(let id):
            state.pickedPersonaId = id
            state.createdPersonaId = nil
        case .startSheetChanged(let isPresented):
            state.isStartSheetPresented = isPresented
            if !isPresented { state.expandedSheetRow = nil }
        case .sheetRowToggled(let row):
            state.expandedSheetRow = row
        case .startingChatChanged(let isStarting):
            state.isStartingChat = isStarting
        default:
            break
        }
        return state
    }

    /// 다시 읽기는 진행 중인 읽기를 새로 시작해 늦은 응답이 새 응답을 덮지 않게 합니다.
    private func load(showsProgress: Bool) {
        let details = details
        let storyId = storyId
        if showsProgress { dispatch(.loadStarted) }
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            switch try await details.storyDetail(id: storyId) {
            case .success(let detail):
                await output.send(.loaded(detail))
            case .failure(let error):
                // 본문이 있는 갱신의 실패는 알리지 않습니다.
                guard showsProgress else { return }
                await output.send(.loadFailed(Self.loadError(error)))
            }
        }
    }

    private nonisolated static func loadError(_ error: DomainError) -> StoryDetailLoadError {
        if case .server(404, _, _) = error { return .notFound }
        return .general
    }
}
