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
    /// 더보기 메뉴의 항목입니다. 시스템 메뉴가 닫히면서 보내므로 다음 시트나 알림창과 겹치지 않습니다.
    case chooseOption(StoryDetailOption)
    case cancelDelete
    case confirmDelete
    case cancelBlockAuthor
    case confirmBlockAuthor
    /// 차단한 작성자의 스토리 안내에 있는 차단 해제하기입니다. 확인 없이 해제하고 같은 상세를 다시 읽습니다.
    case unblockAuthor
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
    case blockAuthor
    case delete
}

public enum StoryDetailEvent: Sendable {
    /// 좋아요 값과 요청 중 잠금을 한 번에 바꿔 둘 중 하나만 바뀐 상태가 보이지 않게 합니다.
    case likeChanged((isLiked: Bool, likeCount: Int), isRequesting: Bool)
    case likeRequestChanged(Bool)
    case deleteConfirmChanged(Bool)
    case deletingChanged(Bool)
    /// 삭제가 실패했습니다. 확인창과 삭제 중 상태를 한 번에 닫아 그 사이에 확인창이 다시 뜨지 않게 합니다.
    case deleteFailed
    case blockAuthorConfirmChanged(Bool)
    case blockingAuthorChanged(Bool)
    /// 차단이 실패했습니다. 확인창과 차단 중 상태를 한 번에 닫아 그 사이에 확인창이 다시 뜨지 않게 합니다.
    case blockAuthorFailed
    case unblockingAuthorChanged(Bool)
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
    /// 작성자를 차단했습니다. 화면은 알리고 앞 화면으로 돌아갑니다.
    case authorBlocked
    /// 공식 계정처럼 서버가 차단을 받지 않는 작성자입니다. 상세 응답으로는 미리 구분할 수 없습니다.
    case authorNotBlockable
    case blockAuthorFailed
    case authorUnblocked
    case unblockAuthorFailed
    case openChat(chatId: String)
    case openPersonaCreate
    case personaLimitReached
    case chatStartFailed
    /// 다른 기기 등에서 차단한 작성자의 스토리라 서버가 새 채팅을 거절했습니다.
    case chatStartAuthorBlocked
    /// 게스트입니다. 앱이 로그인 화면을 띄웁니다. 시작 시트를 열려던 것이면 로그인 뒤 이어 열고, 나머지는 다시 하지 않습니다.
    case loginRequired(opensStartSheet: Bool)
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
        case blockAuthor
        case unblockAuthor
        case personas
        case refreshPersonas
        case startChat
        case login
    }

    /// 좋아요 응답 뒤 다시 누르기를 막는 시간입니다.
    static let likeCooldown = Duration.milliseconds(500)

    private let storyId: String
    private let details: any StoryDetailSource
    private let likes: any StoryLiking
    private let deletion: any StoryDeletion
    private let authorBlocks: any AuthorBlocking
    private let report: StoryReportController
    private let personas: any PersonaAccess
    private let chats: any ChatStarter
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private let isMember: @MainActor () -> Bool
    private var hasAppeared = false
    /// 시트에서 페르소나 생성으로 떠났습니다. 다음에 보일 때 시트를 한 번 다시 엽니다.
    private var reopensSheetOnReturn = false

    /// - Parameter isMember: 지금 회원인지입니다. 상세를 보는 동안 로그인할 수 있어 쓸 때마다 묻습니다.
    public convenience init(
        storyId: String,
        details: any StoryDetailSource,
        likes: any StoryLiking,
        deletion: any StoryDeletion,
        authorBlocks: any AuthorBlocking,
        reports: StoryReportSubmitter,
        personas: any PersonaAccess,
        chats: any ChatStarter,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        isMember: @escaping @MainActor () -> Bool
    ) {
        self.init(
            storyId: storyId,
            details: details,
            likes: likes,
            deletion: deletion,
            authorBlocks: authorBlocks,
            report: StoryReportController(source: .storyDetail, submitter: reports, analytics: analytics),
            personas: personas,
            chats: chats,
            analytics: analytics,
            clock: clock,
            isMember: isMember
        )
    }

    init(
        storyId: String,
        details: any StoryDetailSource,
        likes: any StoryLiking,
        deletion: any StoryDeletion,
        authorBlocks: any AuthorBlocking,
        report: StoryReportController,
        personas: any PersonaAccess,
        chats: any ChatStarter,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        isMember: @escaping @MainActor () -> Bool
    ) {
        self.storyId = storyId
        self.details = details
        self.likes = likes
        self.deletion = deletion
        self.authorBlocks = authorBlocks
        self.report = report
        self.personas = personas
        self.chats = chats
        self.analytics = analytics
        self.clock = clock
        self.isMember = isMember
        super.init(initialState: StoryDetailState())
    }

    public override func handle(_ intent: StoryDetailIntent) async {
        switch intent {
        case .toggleLike:
            await toggleLike()
        case .chooseOption, .cancelDelete, .confirmDelete, .cancelBlockAuthor, .confirmBlockAuthor, .unblockAuthor:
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
                observeLogin()
            }
            returned()
            // 좋아요 요청 중의 복귀는 낙관 반영을 덮지 않도록, 차단과 해제 중의 복귀는 그 결과가 화면을 정하도록 다시 읽지 않습니다.
            guard !isRunning(Work.like), !isRunning(Work.blockAuthor), !isRunning(Work.unblockAuthor) else { return }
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
        refreshPersonas()
    }

    private func refreshPersonas() {
        guard isMember() else { return }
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

    /// 게스트로 연 상세에서 회원이 되는 순간을 한 번 기다립니다. 로그인 화면은 위에 덮였다 걷혀 `appeared`가 다시 오지 않습니다.
    private func observeLogin() {
        let isMember = isMember
        guard !isMember() else { return }
        let memberships = Observations { isMember() }
        launch(Work.login) { [weak self] _ throws(CancellationError) in
            for await isMember in memberships where isMember {
                await self?.becameMember()
                return
            }
        }
    }

    /// 좋아요, 소유와 엔딩 이력은 회원마다 다르므로 다시 읽습니다.
    private func becameMember() async {
        refreshPersonas()
        await awaitDispatchedEvents()
        load(showsProgress: state.detail == nil)
    }

    private func handleChatStart(_ intent: StoryDetailIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .openStartSheet:
            guard state.detail != nil, !state.isStartingChat, !state.isLeaving else { return }
            guard isMember() else {
                emit(.loginRequired(opensStartSheet: true))
                return
            }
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
            case .failure(let error):
                await output.send(.startingChatChanged(false))
                await output.emit(error.isAuthorBlocked ? .chatStartAuthorBlocked : .chatStartFailed)
            }
        }
        if started { dispatch(.startingChatChanged(true)) }
    }

    private func toggleLike() async {
        guard !isRunning(Work.like) else { return }
        await awaitDispatchedEvents()
        guard state.canLike, !state.isLeaving, let detail = state.detail else { return }
        guard isMember() else {
            emit(.loginRequired(opensStartSheet: false))
            return
        }
        let previous = (isLiked: detail.isLiked, likeCount: detail.likeCount)
        let next = (isLiked: !detail.isLiked, likeCount: max(0, detail.likeCount + (detail.isLiked ? -1 : 1)))
        // 진행 중인 다시 읽기가 응답 전 값으로 낙관 반영을 덮지 않게 멈추고 좋아요가 끝난 뒤 다시 읽습니다. 로그인 직후라면
        // 게스트로 받은 좋아요와 소유 여부가 그대로 남습니다.
        let interruptsLoad = isRunning(Work.load)
        cancel(Work.load)
        let likes = likes
        let clock = clock
        let storyId = storyId
        let started = launch(Work.like) { [weak self] output throws(CancellationError) in
            if case .failure = try await likes.setLiked(next.isLiked, storyId: storyId) {
                await output.send(.likeChanged(previous, isRequesting: false))
                await output.emit(.likeFailed)
            }
            await output.send(.likeRequestChanged(false))
            if interruptsLoad { await self?.load(showsProgress: false) }
            // 응답 뒤에도 잠깐 작업을 남겨 그동안 온 누르기를 버립니다.
            try await clock.sleep(for: Self.likeCooldown)
        }
        if started { dispatch(.likeChanged(next, isRequesting: true)) }
    }

    private func handleOptions(_ intent: StoryDetailIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .chooseOption(let option):
            guard !state.isLeaving else { return }
            perform(option)
        case .cancelDelete:
            if !state.isDeleting { dispatch(.deleteConfirmChanged(false)) }
        case .confirmDelete:
            delete()
        case .cancelBlockAuthor:
            if !state.isBlockingAuthor { dispatch(.blockAuthorConfirmChanged(false)) }
        case .confirmBlockAuthor:
            blockAuthor()
        case .unblockAuthor:
            unblockAuthor()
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
            guard !detail.isOwner else { return }
            guard isMember() else {
                emit(.loginRequired(opensStartSheet: false))
                return
            }
            report.handle(.open(storyId: detail.id), state: state.report, store: self) { .report($0) }
        case .blockAuthor:
            guard detail.canBlockAuthor else { return }
            guard isMember() else {
                emit(.loginRequired(opensStartSheet: false))
                return
            }
            dispatch(.blockAuthorConfirmChanged(true))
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
            state.isUnblockingAuthor = false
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
            // 보던 상세가 차단 안내로 바뀌면 그 위의 시트와 확인창도 걷습니다.
            state.isStartSheetPresented = false
            state.expandedSheetRow = nil
            state.isBlockAuthorConfirmPresented = false
        case .startSettingSelected(let id):
            state.selectedStartSettingId = id
        case .imageViewerChanged(let url):
            state.imageViewerURL = url
        default:
            state = state.reducedActions(event)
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
                // 본문이 있는 갱신의 실패는 알리지 않습니다. 그사이 작성자를 차단했으면 본문을 둘 수 없습니다.
                guard showsProgress || error.isAuthorBlocked else { return }
                await output.send(.loadFailed(Self.loadError(error)))
            }
        }
    }

    private nonisolated static func loadError(_ error: DomainError) -> StoryDetailLoadError {
        if error.isAuthorBlocked { return .authorBlocked }
        if case .server(404, _, _) = error { return .notFound }
        return .general
    }
}

// MARK: 작성자 차단

extension StoryDetailStore {
    fileprivate func blockAuthor() {
        guard state.detail?.canBlockAuthor == true else { return }
        guard !isRunning(Work.blockAuthor) else { return }
        // 이미 차단된 뒤의 응답으로 차단 안내가 비치지 않게 진행 중인 다시 읽기를 멈추고, 차단하지 못하면 다시 읽습니다.
        let interruptsLoad = isRunning(Work.load)
        cancel(Work.load)
        let authorBlocks = authorBlocks
        let storyId = storyId
        let started = launch(Work.blockAuthor) { [weak self] output throws(CancellationError) in
            switch try await authorBlocks.blockAuthor(ofStory: storyId) {
            case .success:
                // 화면이 곧 사라지므로 차단 중 상태를 풀지 않아 본문이 잠깐 되살아나지 않게 합니다.
                await output.emit(.authorBlocked)
            case .failure(let error):
                await output.send(.blockAuthorFailed)
                if case .server(_, "AUTHOR_NOT_BLOCKABLE", _) = error {
                    await output.emit(.authorNotBlockable)
                } else {
                    await output.emit(.blockAuthorFailed)
                }
                if interruptsLoad { await self?.load(showsProgress: false) }
            }
        }
        if started { dispatch(.blockingAuthorChanged(true)) }
    }

    fileprivate func unblockAuthor() {
        guard state.content == .authorBlocked else { return }
        let authorBlocks = authorBlocks
        let storyId = storyId
        let started = launch(Work.unblockAuthor) { [weak self] output throws(CancellationError) in
            switch try await authorBlocks.unblockAuthor(ofStory: storyId) {
            case .success:
                await output.emit(.authorUnblocked)
                // 버튼 잠금은 골격이 뜨면서 함께 풉니다.
                await self?.load(showsProgress: true)
            case .failure:
                await output.send(.unblockingAuthorChanged(false))
                await output.emit(.unblockAuthorFailed)
            }
        }
        if started { dispatch(.unblockingAuthorChanged(true)) }
    }
}
