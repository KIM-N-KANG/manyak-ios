import Foundation
import ManyakCommon
import ManyakReport

public enum StoryDetailLoadError: Equatable, Sendable {
    /// 없거나 읽을 수 없는 스토리입니다. 다시 시도를 두지 않습니다.
    case notFound
    /// 요청한 회원이 차단한 작성자의 스토리입니다. 해제하면 다시 읽을 수 있습니다.
    case authorBlocked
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
    var isDeleteConfirmPresented = false
    var isDeleting = false
    var isBlockAuthorConfirmPresented = false
    /// 차단 중입니다. 성공하면 화면이 사라지므로 풀지 않습니다.
    var isBlockingAuthor = false
    var isUnblockingAuthor = false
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

    /// 끝나면 이 화면을 떠나는 요청 중입니다. 뒤로 조작과 다른 동작을 막습니다.
    var isLeaving: Bool {
        isDeleting || isBlockingAuthor
    }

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
        case .authorBlocked: return .authorBlocked
        case .general: return .failed
        case nil: return .loading
        }
    }
}

enum StoryDetailContent: Equatable {
    case loading
    case notFound
    case authorBlocked
    case failed
    case detail
}

extension StoryDetailState {
    /// 좋아요, 삭제와 신고처럼 본문을 다시 읽지 않는 Event입니다.
    func reducedActions(_ event: StoryDetailEvent) -> StoryDetailState {
        var state = self
        switch event {
        case .likeChanged(let like, let isRequesting):
            state.detail = state.detail?.withLike(isLiked: like.isLiked, likeCount: like.likeCount)
            state.isTogglingLike = isRequesting
        case .likeRequestChanged(let isRequesting):
            state.isTogglingLike = isRequesting
        case .deleteConfirmChanged(let isPresented):
            state.isDeleteConfirmPresented = isPresented
        case .deletingChanged(let isDeleting):
            state.isDeleting = isDeleting
        case .deleteFailed:
            state.isDeleteConfirmPresented = false
            state.isDeleting = false
        case .dismissedForExternalEntry:
            state.isStartSheetPresented = false
            state.expandedSheetRow = nil
            state.isStartingChat = false
            state.imageViewerURL = nil
            // 보낸 삭제는 끝까지 기다립니다. 확인만 띄운 상태면 닫습니다.
            if !state.isDeleting { state.isDeleteConfirmPresented = false }
            if !state.isBlockingAuthor { state.isBlockAuthorConfirmPresented = false }
        case .report(let event):
            state.report = state.report.reduced(event)
        default:
            state = state.reducedAuthorBlock(event).reducedChatStart(event)
        }
        return state
    }

    private func reducedAuthorBlock(_ event: StoryDetailEvent) -> StoryDetailState {
        var state = self
        switch event {
        case .blockAuthorConfirmChanged(let isPresented):
            state.isBlockAuthorConfirmPresented = isPresented
        case .blockingAuthorChanged(let isBlocking):
            state.isBlockingAuthor = isBlocking
        case .blockAuthorFailed:
            state.isBlockAuthorConfirmPresented = false
            state.isBlockingAuthor = false
        case .unblockingAuthorChanged(let isUnblocking):
            state.isUnblockingAuthor = isUnblocking
        default:
            break
        }
        return state
    }

    private func reducedChatStart(_ event: StoryDetailEvent) -> StoryDetailState {
        var state = self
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
}
