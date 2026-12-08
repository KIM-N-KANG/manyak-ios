/// 홈, 탐색, 검색과 온보딩이 함께 쓰는 공개 스토리 카드 한 장입니다. 서버의 목록 카드와 같은 내용을 담습니다.
public struct StorySummary: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let oneLineIntro: String
    /// 서버 순서의 장르 이름입니다.
    public let genres: [String]
    /// 작은 표지 주소입니다. 표지가 없는 스토리는 `nil`입니다.
    public let thumbnailURL: String?
    public let isOriginal: Bool
    public let turnCount: Int
    public let likeCount: Int
    /// 게스트가 만든 스토리는 작성자가 없습니다.
    public let authorNickname: String?

    public init(
        id: String,
        title: String,
        oneLineIntro: String,
        genres: [String],
        thumbnailURL: String?,
        isOriginal: Bool,
        turnCount: Int,
        likeCount: Int,
        authorNickname: String?
    ) {
        self.id = id
        self.title = title
        self.oneLineIntro = oneLineIntro
        self.genres = genres
        self.thumbnailURL = thumbnailURL
        self.isOriginal = isOriginal
        self.turnCount = turnCount
        self.likeCount = likeCount
        self.authorNickname = authorNickname
    }
}

/// 커서로 이어 받는 스토리 목록의 한 페이지입니다.
public struct StoryPage: Equatable, Sendable {
    public let items: [StorySummary]
    /// 같은 순서의 다음 페이지 커서입니다. 마지막 페이지는 `nil`입니다.
    public let nextCursor: String?

    public init(items: [StorySummary], nextCursor: String?) {
        self.items = items
        self.nextCursor = nextCursor
    }
}
