import GRDB

/// 간편 제작 편집 행입니다. JSON 열은 이 단계에서 해석하지 않고 문자열로 둡니다.
struct PendingStoryCreationRecord: Codable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "pending_story_creation"

    var draftId: String
    var ownerId: String
    var stage: PendingCreationStage
    var generationCommand: String?
    var completionCommand: String?
    var generation: String?
    var progress: String?
    var keywordSnapshot: String?
    /// 처음 행을 만든 시각(Unix epoch 밀리초)입니다. 같은 행을 다시 써도 바꾸지 않습니다.
    var createdAt: Int64?
    /// nil은 기기 세션, 0은 서버에 아직 저장한 적 없는 서버 세션, 그 밖은 기록 당시의 서버 기준 version입니다.
    var serverDraftVersion: Int64?
}

/// 완성 요청 행입니다. 결과 반영, 재전송과 삭제의 단위는 `requestId`입니다.
struct StoryCompletionRequestRecord: Codable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "story_completion_request"

    var requestId: String
    var ownerId: String
    var completionCommand: String
    var generationCommand: String?
    var generation: String
    var progress: String
    var submittedAt: Int64
    var status: CompletionRequestStatus
    var storyId: String?
    var storyTitle: String?
    var createdAt: Int64?
    var serverDraftVersion: Int64?

    init(
        requestId: String,
        ownerId: String,
        completionCommand: String,
        generationCommand: String?,
        generation: String,
        progress: String,
        submittedAt: Int64,
        status: CompletionRequestStatus,
        storyId: String? = nil,
        storyTitle: String? = nil,
        createdAt: Int64?,
        serverDraftVersion: Int64?
    ) {
        self.requestId = requestId
        self.ownerId = ownerId
        self.completionCommand = completionCommand
        self.generationCommand = generationCommand
        self.generation = generation
        self.progress = progress
        self.submittedAt = submittedAt
        self.status = status
        self.storyId = storyId
        self.storyTitle = storyTitle
        self.createdAt = createdAt
        self.serverDraftVersion = serverDraftVersion
    }

    /// 완성된 스토리 ID 없이 완료로 남은 행은 결과를 다시 확인하도록 진행 중으로 읽습니다.
    func normalized() -> Self {
        guard status == .completed, storyId?.isEmpty ?? true else { return self }
        var copy = self
        copy.status = .pending
        return copy
    }
}

/// 일반 제작 202 접수로 쓴 초안 ID입니다. 그 ID의 늦은 저장을 거절하고 같은 ID를 다시 쓰지 않게 합니다.
struct GeneralStoryDraftRecord: Codable, Equatable, Sendable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "general_story_draft"

    var ownerId: String
    var draftId: String
    var acceptedSubmissionId: String
}
