import Foundation

/// 채팅 목록의 카드 하나입니다. 목록 순서는 서버의 최근 활동순 그대로입니다.
public struct ChatSummary: Equatable, Sendable, Identifiable {
    public let id: String
    /// 참조 스토리 ID입니다. 지워졌거나 비면 `nil`입니다.
    public let storyId: String?
    /// 참조 스토리 제목입니다. 지워졌거나 공백뿐이면 `nil`이고 화면은 "삭제된 스토리"로 씁니다.
    public let storyTitle: String?
    public let thumbnailURL: URL?
    /// 마지막으로 생성된 이야기 일부입니다. 완료 턴이 없거나 비면 `nil`입니다.
    public let lastStoryPreview: String?
    public let turnCount: Int
    /// 마지막 진행 시각입니다. 읽지 못하면 `nil`이고 카드는 시각만 뺍니다.
    public let updatedAt: Date?

    public init(
        id: String,
        storyId: String?,
        storyTitle: String?,
        thumbnailURL: URL?,
        lastStoryPreview: String?,
        turnCount: Int,
        updatedAt: Date?
    ) {
        self.id = id
        self.storyId = storyId
        self.storyTitle = storyTitle
        self.thumbnailURL = thumbnailURL
        self.lastStoryPreview = lastStoryPreview
        self.turnCount = turnCount
        self.updatedAt = updatedAt
    }

    /// 신고와 새 채팅을 낼 수 있는 참조 스토리가 있는지입니다. 채팅방 상세와 같은 조건입니다.
    public var hasStory: Bool {
        storyId != nil && storyTitle != nil
    }
}
