import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakReport

/// 카드 옵션(공유, 신고, 삭제)이 쓰는 의존입니다. 앱 조립이 한 번 만들어 목록 Store에 넘깁니다.
@MainActor
public struct ChatListOptionServices {
    let actions: any ChatMenuActions
    let reports: StoryReportSubmitter
    let webURL: URL?

    /// - Parameter webURL: 공유 링크의 웹 주소입니다. 없으면 공유는 실패로 안내합니다.
    public init(actions: any ChatMenuActions, reports: StoryReportSubmitter, webURL: URL?) {
        self.actions = actions
        self.reports = reports
        self.webURL = webURL
    }
}

extension ChatListStore {
    func handleOptions(_ intent: ChatListIntent) async {
        // 삭제와 신고는 State로 판단하므로 앞 입력의 반영을 기다립니다.
        await awaitDispatchedEvents()
        switch intent {
        case .optionsOpened(let chatId):
            analytics.track(.chatListOptionsOpened(chatId: chatId))
        case .share(let chat):
            share(chat)
        case .openReport(let chat):
            guard chat.hasStory, state.deletingChatId != chat.id else { return }
            report.handle(.open(storyId: chat.storyId), state: state.report, store: self) { .report($0) }
        case .report(let intent):
            report.handle(intent, state: state.report, store: self) { .report($0) }
        case .requestDelete(let chat):
            guard state.deletingChatId == nil else { return }
            dispatch(.deleteConfirmationChanged(chat))
        case .confirmDelete(let chat):
            dispatch(.deleteConfirmationChanged(nil))
            delete(chat)
        case .cancelDelete:
            dispatch(.deleteConfirmationChanged(nil))
        default:
            break
        }
    }

    /// 턴 수와 제목은 누른 시점 카드의 값입니다. 발급 중에는 다른 카드의 공유도 받지 않습니다.
    private func share(_ chat: ChatSummary) {
        guard state.deletingChatId != chat.id else { return }
        let title = chat.storyTitle ?? ChatText.deletedStory
        let turnCount = chat.turnCount
        let actions = options.actions
        let webURL = options.webURL
        let chatId = chat.id
        let started = launch(Work.share) { output throws(CancellationError) in
            let result = try await actions.createShare(chatId: chatId)
            await output.send(.shareChanged(inProgress: false))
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
        dispatch(.shareChanged(inProgress: true))
    }

    /// 한 번에 한 카드만 지웁니다. 성공(이미 없는 404 포함)하면 그 카드만 빼고, 실패하면 잠금을 풀고 알립니다.
    private func delete(_ chat: ChatSummary) {
        guard state.deletingChatId == nil else { return }
        let actions = options.actions
        let analytics = analytics
        let chatId = chat.id
        let started = launch(Work.delete) { output throws(CancellationError) in
            switch try await actions.deleteChat(id: chatId) {
            case .success:
                analytics.track(.chatListChatDeleted(chatId: chatId))
                await output.send(.deleteFinished(chatId: chatId, removed: true))
                await output.emit(.deleted)
            case .failure:
                await output.send(.deleteFinished(chatId: chatId, removed: false))
                await output.emit(.deleteFailed)
            }
        }
        if started { dispatch(.deleteStarted(chatId: chatId)) }
    }
}
