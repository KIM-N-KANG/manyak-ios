import Foundation

/// 제작 탭 "진행 중" 구역의 만들던 스토리 카드입니다. 간편 제작의 기기 기록과 서버 초안, 일반 제작의 서버 초안을 합친 값입니다.
public struct CreationDraftSummary: Equatable, Sendable, Identifiable {
    public enum Stage: Hashable, Sendable {
        case keyword
        /// 스토리라인을 만드는 중입니다. 기기 기록에만 있습니다.
        case generatingStorylines
        case storyline
        case additionalInfo
        case general
    }

    /// 이어서 만들 때 열 단계입니다.
    public enum ResumePoint: Hashable, Sendable {
        case keyword
        case storyline
        case additionalInfo(storylineIndex: Int)
        case general
    }

    public let draftId: String
    public let stage: Stage
    public let resumePoint: ResumePoint
    /// 처음 저장한 시각입니다. 모르면 `nil`이고 목록 뒤에 놓입니다.
    public let createdAt: Date?
    /// 일반 제작 초안의 제목입니다. 간편 제작은 없습니다.
    public let title: String?
    public let oneLineIntro: String?
    public let thumbnailURL: String?
    /// 서버 초안 카드입니다. 같은 초안 ID의 기기 기록과 서버 초안이 함께 보일 때 둘을 가릅니다.
    public let onServer: Bool

    /// 기기 기록과 서버 카드가 같은 초안 ID로 함께 보일 수 있어 둘을 합쳐 식별합니다.
    public var id: String { onServer ? "server/\(draftId)" : "device/\(draftId)" }

    public init(
        draftId: String,
        stage: Stage,
        resumePoint: ResumePoint,
        createdAt: Date?,
        title: String? = nil,
        oneLineIntro: String? = nil,
        thumbnailURL: String? = nil,
        onServer: Bool
    ) {
        self.draftId = draftId
        self.stage = stage
        self.resumePoint = resumePoint
        self.createdAt = createdAt
        self.title = title
        self.oneLineIntro = oneLineIntro
        self.thumbnailURL = thumbnailURL
        self.onServer = onServer
    }
}

/// 제작 탭 "내 스토리" 구역 맨 위의 완성 요청 카드입니다. 완료되면 같은 자리에서 완성 스토리 카드로 바뀝니다.
public struct CompletionRequestSummary: Equatable, Sendable, Identifiable {
    public enum Status: Hashable, Sendable {
        case completing
        case completed(storyId: String, title: String)
    }

    public let requestId: String
    public let status: Status
    public let submittedAt: Date
    /// 원 초안을 처음 저장한 시각입니다. 완성 중 카드의 저장 시각으로 보입니다.
    public let createdAt: Date?

    public var id: String { requestId }

    public init(requestId: String, status: Status, submittedAt: Date, createdAt: Date?) {
        self.requestId = requestId
        self.status = status
        self.submittedAt = submittedAt
        self.createdAt = createdAt
    }
}

/// 완성 요청이 확정 실패해 추가 정보 초안으로 돌아간 이유입니다. 보이는 제작 탭이 알립니다.
public enum CompletionFailure: Equatable, Sendable {
    case failed
    case contentRejected
}

/// 제작 기록이 바뀌었음을 제작 탭에 알리는 신호입니다.
public enum CreationProgressChange: Equatable, Sendable {
    /// 기기 기록이나 완성 요청이 바뀌었습니다. 카드를 다시 읽습니다.
    case recordsChanged
    /// 회원 프로필이 도착하거나 바뀌었습니다. 회원 ID가 없어 비어 있던 카드를 다시 읽습니다.
    case memberChanged
    /// 일반 제작 등록이나 수정이 접수됐습니다. 제출본과 내 스토리를 다시 읽습니다.
    case submissionChanged
    case completionFailed(CompletionFailure)
}
