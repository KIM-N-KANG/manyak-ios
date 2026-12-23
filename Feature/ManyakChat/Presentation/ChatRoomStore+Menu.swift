import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakReport

/// 헤더 더보기 메뉴 시트와 메뉴의 이프 내역 조작입니다.
///
/// 시트의 항목은 화면이 시트를 닫은 뒤에 보냅니다. 그래서 항목이 띄우는 시트나 알림창이 메뉴 시트와 겹치지 않습니다.
public enum ChatMenuIntent: Sendable {
    /// 메뉴 시트를 엽니다. 삭제 중이거나 방이 열리기 전에는 열지 않습니다.
    case open
    /// 메뉴 시트를 닫습니다. 항목을 눌러도 먼저 이것으로 닫습니다.
    case close
    /// 이프 내역 시트를 엽니다. 열 때마다 첫 페이지부터 읽습니다.
    case openHistory
    case history(CreditHistoryIntent)
    /// 이프 내역 시트를 닫습니다. 읽던 조회는 취소합니다.
    case closeHistory
    /// 이프 충전 화면으로 갑니다.
    case charge
    /// 같은 스토리의 기본 시작 설정과 기본 주인공으로 새 채팅을 만들어 지금 방을 바꿉니다.
    case newChat
    case share
    case report
    /// 삭제 확인 알림창을 엽니다.
    case delete
    /// 확인창이 닫히며 보내는 취소가 먼저 와도 확정은 진행합니다.
    case confirmDelete
    case cancelDelete
}

public enum ChatMenuEvent: Sendable {
    case presentedChanged(Bool)
    case historyOpened
    case history(CreditHistoryEvent)
    case historyClosed
    case newChatChanged(inProgress: Bool)
    case shareChanged(inProgress: Bool)
    case deleteConfirmationChanged(Bool)
    case deleteChanged(inProgress: Bool)
}

/// 메뉴 시트, 메뉴가 연 화면과 진행 중인 메뉴 요청입니다.
public struct ChatMenuState: Equatable, Sendable {
    /// 메뉴 시트가 열려 있습니다.
    public internal(set) var isPresented = false
    /// 이프 내역 시트입니다. `nil`이면 닫혀 있습니다.
    public internal(set) var history: CreditHistoryState?
    /// 내역 새로고침을 누른 수입니다. 늘 때마다 목록을 맨 위로 올립니다.
    var historyRefreshCount = 0
    var isStartingNewChat = false
    var isSharing = false
    var isDeleteConfirmPresented = false
    /// 삭제 요청 중입니다. 방 전체 조작을 잠급니다.
    public internal(set) var isDeleting = false

    static func reduced(_ state: ChatMenuState, _ event: ChatMenuEvent) -> ChatMenuState {
        var state = state
        switch event {
        case .presentedChanged(let presented):
            state.isPresented = presented
        case .historyOpened:
            state.history = CreditHistoryState()
        case .history(let event):
            if event == .refreshStarted { state.historyRefreshCount += 1 }
            state.history = state.history?.reduced(event)
        case .historyClosed:
            state.history = nil
        case .newChatChanged(let inProgress):
            state.isStartingNewChat = inProgress
        case .shareChanged(let inProgress):
            state.isSharing = inProgress
        case .deleteConfirmationChanged(let presented):
            state.isDeleteConfirmPresented = presented
        case .deleteChanged(let inProgress):
            state.isDeleting = inProgress
        }
        return state
    }
}

/// 공유 시트에 넘길 글입니다. 제목은 공유 시트 머리에 보입니다.
public struct ChatShareMessage: Equatable, Sendable {
    public let title: String
    public let text: String
}

/// 메뉴와 이프 부족 시트가 쓰는 의존입니다. 앱 조립이 한 번 만들어 채팅방 Store에 넘깁니다.
@MainActor
public struct ChatRoomMenuServices {
    let actions: any ChatMenuActions
    let starter: any ChatStarter
    let attendance: any AttendanceClaimer
    let transactions: any CreditTransactionReader
    let reports: StoryReportSubmitter
    let webURL: URL?

    /// - Parameter webURL: 공유 링크의 웹 주소입니다. 없으면 공유는 실패로 안내합니다.
    public init(
        actions: any ChatMenuActions,
        starter: any ChatStarter,
        attendance: any AttendanceClaimer,
        transactions: any CreditTransactionReader,
        reports: StoryReportSubmitter,
        webURL: URL?
    ) {
        self.actions = actions
        self.starter = starter
        self.attendance = attendance
        self.transactions = transactions
        self.reports = reports
        self.webURL = webURL
    }
}

extension ChatRoomStore {
    /// 메뉴와 메뉴가 방 위에 띄우는 시트입니다.
    func handleOverlays(_ intent: ChatRoomIntent) async {
        switch intent {
        case .menu(let intent):
            await handleMenu(intent)
        case .shortage(let intent):
            await handleShortage(intent)
        case .report(let intent):
            // 제출은 보낼 내용을 state로 정하므로 앞 입력의 반영을 기다립니다.
            await awaitDispatchedEvents()
            report.handle(intent, state: state.report, store: self) { .report($0) }
        case .dismissForExternalEntry:
            await dismissForExternalEntry()
        case .tour(let intent):
            await handleTour(intent)
        default:
            break
        }
    }

    private func handleMenu(_ intent: ChatMenuIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .open, .close, .openHistory, .history, .closeHistory:
            handleMenuSheets(intent)
        case .charge:
            emit(.openCreditCharge)
        case .newChat:
            startNewChat()
        case .share:
            share()
        case .report:
            guard let detail = state.detail, detail.hasStory else { return }
            report.handle(.open(storyId: detail.storyId), state: state.report, store: self) { .report($0) }
        case .delete:
            guard canDelete else { return }
            dispatch(.menu(.deleteConfirmationChanged(true)))
        case .confirmDelete:
            dispatch(.menu(.deleteConfirmationChanged(false)))
            delete()
        case .cancelDelete:
            dispatch(.menu(.deleteConfirmationChanged(false)))
        }
    }

    /// 메뉴 시트와 이프 내역 시트입니다. 삭제 중이거나 방이 열리기 전에는 메뉴 시트를 열지 않습니다.
    private func handleMenuSheets(_ intent: ChatMenuIntent) {
        switch intent {
        case .open:
            // 모델 버튼과 더보기를 연달아 눌러도 시트 하나만 엽니다.
            guard state.content == .room, !state.presentsSheet, !state.menu.isDeleting else { return }
            dispatch(.menu(.presentedChanged(true)))
        case .close:
            guard state.menu.isPresented else { return }
            dispatch(.menu(.presentedChanged(false)))
        case .openHistory:
            guard state.menu.history == nil else { return }
            dispatch(.menu(.historyOpened))
            history(.load, state: CreditHistoryState())
        case .history(let intent):
            guard let current = state.menu.history else { return }
            history(intent, state: current)
        case .closeHistory:
            guard let current = state.menu.history else { return }
            closeHistory(current)
        default:
            break
        }
    }

    /// 닫힘을 조회 취소보다 먼저 반영합니다. 바깥 탭으로 닫힌 시트는 바인딩을 끈 뒤 화면을 다시 그리는데, 취소가 먼저 반영되면
    /// 그 사이 내역이 아직 열린 상태로 보여 시스템이 시트를 다시 띄웁니다.
    private func closeHistory(_ current: CreditHistoryState) {
        dispatch(.menu(.historyClosed))
        history(.leave, state: current)
    }

    private func history(_ intent: CreditHistoryIntent, state: CreditHistoryState) {
        historyController.handle(
            intent,
            state: state,
            store: self,
            event: { .menu(.history($0)) },
            refreshFailed: .historyRefreshFailed
        )
    }

    /// 성공하면 이 방이 새 방으로 바뀌므로 진행 표시를 풀지 않습니다.
    private func startNewChat() {
        guard let detail = state.detail, detail.hasStory, let storyId = detail.storyId, !state.menu.isDeleting,
            !state.isForking
        else { return }
        let starter = menuServices.starter
        let started = launch(Work.newChat) { output throws(CancellationError) in
            switch try await starter.startChat(storyId: storyId, startSettingId: nil, personaId: nil) {
            case .success(let chatId):
                await output.emit(.openChat(chatId: chatId))
            case .failure(let error):
                await output.send(.menu(.newChatChanged(inProgress: false)))
                await output.emit(error.isAuthorBlocked ? .newChatAuthorBlocked : .newChatFailed)
            }
        }
        if started { dispatch(.menu(.newChatChanged(inProgress: true))) }
    }

    /// 턴 수와 제목은 누른 시점의 값입니다. 발급 사이에 턴이 늘어도 누른 때의 글을 보냅니다.
    private func share() {
        guard let detail = state.detail, !state.menu.isDeleting else { return }
        let turnCount = detail.turns.count
        let title = state.title ?? ChatText.deletedStory
        let actions = menuServices.actions
        let webURL = menuServices.webURL
        let chatId = chatId
        let started = launch(Work.share) { output throws(CancellationError) in
            let result = try await actions.createShare(chatId: chatId)
            await output.send(.menu(.shareChanged(inProgress: false)))
            guard case .success(let shareId) = result, let webURL else {
                await output.emit(.shareFailed)
                return
            }
            let link = webURL.appending(path: "share/\(shareId)").absoluteString
            let text = ChatText.shareMessage(storyTitle: title, turnCount: turnCount, link: link)
            await output.emit(.share(ChatShareMessage(title: title, text: text)))
        }
        guard started else { return }
        analytics.track(.chatShareButtonClicked(chatId: chatId, turnNumber: turnCount))
        dispatch(.menu(.shareChanged(inProgress: true)))
    }

    /// 새 채팅이나 포크가 방을 바꾸는 중에 지우면 어느 쪽이 먼저 끝나도 남은 쪽 결과를 알릴 수 없어 막습니다.
    private var canDelete: Bool {
        !state.menu.isDeleting && !state.menu.isStartingNewChat && !state.isForking
    }

    /// 진행 중인 생성은 끊지 않습니다. 삭제가 실패하면 방을 그대로 이어 써야 하기 때문입니다.
    private func delete() {
        guard canDelete else { return }
        let actions = menuServices.actions
        let chatId = chatId
        let started = launch(Work.delete) { output throws(CancellationError) in
            switch try await actions.deleteChat(id: chatId) {
            case .success:
                await output.emit(.deleted)
            case .failure:
                await output.send(.menu(.deleteChanged(inProgress: false)))
                await output.emit(.deleteFailed)
            }
        }
        if started { dispatch(.menu(.deleteChanged(inProgress: true))) }
    }

    // MARK: 이프 부족

    private func handleShortage(_ intent: CreditShortageIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .charge: analytics.track(.chatShortageChargeClicked)
        case .claimAttendance: analytics.track(.chatShortageAttendanceClicked)
        case .open, .close, .dismissForExternalEntry: break
        }
        // 채팅은 되살린 입력이 방에 그대로 남아 있어 충전 화면을 쌓기만 하면 됩니다.
        shortageController.handle(intent, state: state.shortage, store: self) { output throws(CancellationError) in
            await output.emit(.openCreditCharge)
            return true
        }
    }

    /// 선검사나 서버 402로 생성을 시작하지 못했습니다. 보낸 입력은 이미 되살렸습니다.
    func openCreditShortage() {
        guard !state.shortage.isPresented else { return }
        analytics.track(.chatShortageShown)
        // 생성 중에도 설정 시트와 메뉴 시트를 열 수 있어 402가 그 위로 오면 그 시트를 걷고 엽니다.
        if state.settings.sheet != nil { dispatch(.settings(.sheetChanged(nil))) }
        if state.menu.isPresented { dispatch(.menu(.presentedChanged(false))) }
        shortageController.handle(.open, state: state.shortage, store: self) { _ throws(CancellationError) in false }
    }

    /// 외부 진입이 방 위의 시트와 알림창을 걷습니다. 방은 탭 스택에 남습니다.
    private func dismissForExternalEntry() async {
        await awaitDispatchedEvents()
        shortageController.handle(.dismissForExternalEntry, state: state.shortage, store: self) {
            _ throws(CancellationError) in
            false
        }
        report.handle(.dismissForExternalEntry, state: state.report, store: self) { .report($0) }
        if state.menu.isPresented { dispatch(.menu(.presentedChanged(false))) }
        if let current = state.menu.history { closeHistory(current) }
        if state.menu.isDeleteConfirmPresented { dispatch(.menu(.deleteConfirmationChanged(false))) }
        if state.settings.sheet != nil { dispatch(.settings(.sheetChanged(nil))) }
        dismissTourForExternalEntry()
    }
}
