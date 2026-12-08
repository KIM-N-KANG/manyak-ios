/// 간편 제작 편집 행의 단계입니다. 원시 값은 제작 데이터베이스에 그대로 저장되므로 바꾸지 않습니다.
enum PendingCreationStage: String, Codable, Sendable {
    /// 기기 세션의 키워드 입력입니다.
    case keywordDraft = "KEYWORD_DRAFT"
    /// 스토리라인 생성 중입니다.
    case storylineGeneration = "STORYLINE_GENERATION"
    /// 생성 결과와 추가 정보입니다.
    case storyDraft = "STORY_DRAFT"
}

/// 완성 요청 행의 상태입니다. 원시 값은 제작 데이터베이스에 그대로 저장되므로 바꾸지 않습니다.
enum CompletionRequestStatus: String, Codable, Sendable {
    case pending = "PENDING"
    case completed = "COMPLETED"
}
