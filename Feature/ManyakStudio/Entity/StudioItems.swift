import Foundation

/// 내 스토리 카드입니다. 서버의 생성 최신순을 지킵니다.
public struct StudioStory: Equatable, Sendable, Identifiable {
    public enum Visibility: Equatable, Sendable {
        case `public`
        case `private`
    }

    public let id: String
    public let title: String
    public let oneLineIntro: String
    public let genres: [String]
    public let thumbnailURL: String?
    public let likeCount: Int
    public let turnCount: Int
    public let createdAt: Date?
    /// 서버가 모르는 값을 주면 `nil`이고 뱃지를 그리지 않습니다.
    public let visibility: Visibility?

    public init(
        id: String,
        title: String,
        oneLineIntro: String,
        genres: [String],
        thumbnailURL: String?,
        likeCount: Int,
        turnCount: Int,
        createdAt: Date?,
        visibility: Visibility?
    ) {
        self.id = id
        self.title = title
        self.oneLineIntro = oneLineIntro
        self.genres = genres
        self.thumbnailURL = thumbnailURL
        self.likeCount = likeCount
        self.turnCount = turnCount
        self.createdAt = createdAt
        self.visibility = visibility
    }
}

/// 아직 스토리가 없는 신규 등록의 검수 제출본입니다. 기존 스토리 수정 제출본과 승인된 제출본은 넣지 않습니다.
public struct StorySubmission: Equatable, Sendable, Identifiable {
    public enum Status: String, Equatable, Sendable {
        case pending
        case rejected
        case failed
    }

    public let id: String
    public let status: Status
    public let title: String
    public let thumbnailURL: String?
    public let submittedAt: Date?
    /// 검수가 짚은 칸 수입니다(본문과 이미지).
    public let issueCount: Int
    public let hasImageError: Bool

    public init(
        id: String,
        status: Status,
        title: String,
        thumbnailURL: String?,
        submittedAt: Date?,
        issueCount: Int,
        hasImageError: Bool
    ) {
        self.id = id
        self.status = status
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.submittedAt = submittedAt
        self.issueCount = issueCount
        self.hasImageError = hasImageError
    }
}
