import Foundation
import ManyakDesignSystem

/// 스토리 상세입니다. 서버가 허용한 정보만 담고 프롤로그, 엔딩 조건과 에필로그는 받지 않습니다.
public struct StoryDetail: Equatable, Sendable {
    public struct StartSetting: Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// 상황 설명입니다. 이미지 마커가 섞일 수 있습니다.
        public let startSituation: String
        /// 이 시작 상황에서 닿을 수 있는 엔딩 이름입니다.
        public let endings: [String]

        public init(id: String, name: String, startSituation: String, endings: [String]) {
            self.id = id
            self.name = name
            self.startSituation = startSituation
            self.endings = endings
        }
    }

    public struct Character: Equatable, Sendable {
        public let name: String
        /// 주소 문자열 그대로입니다. 그리기 전에 허용 주소인지 검사합니다.
        public let imageURL: String?
        public let description: String?

        public init(name: String, imageURL: String?, description: String?) {
            self.name = name
            self.imageURL = imageURL
            self.description = description
        }
    }

    public enum Visibility: String, Sendable {
        case `public` = "PUBLIC"
        case `private` = "PRIVATE"
    }

    public let id: String
    public let title: String
    public let oneLineIntro: String
    public let authorNickname: String?
    /// 주요 내용입니다. 없으면 그 구획을 그리지 않습니다.
    public let description: String?
    public let genres: [String]
    /// 히어로용 원본 표지 주소입니다.
    public let thumbnailURL: String?
    public let likeCount: Int
    public let isLiked: Bool
    public let turnCount: Int
    /// 한국 시각 `YYYY-MM-DD`입니다.
    public let createdDate: String?
    public let startSettings: [StartSetting]
    /// 요청 회원이 이 스토리에서 도달한 엔딩 이름입니다.
    public let reachedEndings: [String]
    public let characters: [Character]
    /// 서버가 요청 회원과 소유자를 비교한 결과입니다. 수정, 삭제와 좋아요 비노출은 이 값으로만 정합니다.
    public let isOwner: Bool
    public let visibility: Visibility?

    public init(
        id: String,
        title: String,
        oneLineIntro: String,
        authorNickname: String?,
        description: String?,
        genres: [String],
        thumbnailURL: String?,
        likeCount: Int,
        isLiked: Bool,
        turnCount: Int,
        createdDate: String?,
        startSettings: [StartSetting],
        reachedEndings: [String],
        characters: [Character],
        isOwner: Bool,
        visibility: Visibility?
    ) {
        self.id = id
        self.title = title
        self.oneLineIntro = oneLineIntro
        self.authorNickname = authorNickname
        self.description = description
        self.genres = genres
        self.thumbnailURL = thumbnailURL
        self.likeCount = likeCount
        self.isLiked = isLiked
        self.turnCount = turnCount
        self.createdDate = createdDate
        self.startSettings = startSettings
        self.reachedEndings = reachedEndings
        self.characters = characters
        self.isOwner = isOwner
        self.visibility = visibility
    }

    /// 작성자를 차단할 수 있어 보이는지입니다. 게스트가 만든 스토리는 작성자가 없습니다.
    /// 공식 계정은 응답으로 구분할 수 없어 참이고, 서버가 차단을 거절하면 그때 알립니다.
    public var canBlockAuthor: Bool {
        !isOwner && authorNickname != nil
    }

    /// 표지 주소입니다. URL로 읽을 수 없으면 표지 없음입니다.
    public var coverURL: URL? {
        thumbnailURL.flatMap(URL.init(string:))
    }

    /// 좋아요 상태와 수만 바꾼 사본입니다.
    func withLike(isLiked: Bool, likeCount: Int) -> StoryDetail {
        StoryDetail(
            id: id,
            title: title,
            oneLineIntro: oneLineIntro,
            authorNickname: authorNickname,
            description: description,
            genres: genres,
            thumbnailURL: thumbnailURL,
            likeCount: likeCount,
            isLiked: isLiked,
            turnCount: turnCount,
            createdDate: createdDate,
            startSettings: startSettings,
            reachedEndings: reachedEndings,
            characters: characters,
            isOwner: isOwner,
            visibility: visibility
        )
    }

    /// 주변 인물 그림 가운데 허용 주소를 통과한 것입니다.
    var characterImageURLs: [URL] {
        characters.compactMap { $0.imageURL.flatMap(ManyakImageURL.characterImage) }
    }

    /// 화면에 보일 이미지인지 봅니다. 상황 설명은 본문 글이 아니라 이미지 마커만 봅니다.
    /// 재조회 뒤 열린 뷰어를 둘지, 누른 그림을 열지 정할 때 씁니다.
    func contains(imageURL url: URL) -> Bool {
        url == coverURL || characterImageURLs.contains(url)
            || startSettings.contains { setting in
                ManyakPassage.segments(setting.startSituation).contains { segment in
                    switch segment {
                    case .text: false
                    case .characterImage(_, let marker), .sceneImage(let marker):
                        ManyakImageURL.characterImage(marker) == url
                    }
                }
            }
    }
}
