import Foundation
import ManyakCommon
import ManyakNetwork

/// `GET stories/{storyId}` 응답입니다. 해시태그, 로어북, 주요 사건과 엔딩 조건, 에필로그, 프롤로그는 미리 읽히면
/// 플레이할 것이 남지 않아 받지 않습니다. 식별자 밖의 필드가 빠져도 화면 전체가 실패하지 않게 기본값을 둡니다.
struct StoryDetailDTO: Decodable, Sendable {
    struct Author: Decodable, Sendable {
        let nickname: String?
    }

    struct Ending: Decodable, Sendable {
        let name: String?
    }

    struct StartSetting: Decodable, Sendable {
        let id: String
        let name: String?
        let startSituation: String?
        let endings: [Ending]?
    }

    struct Character: Decodable, Sendable {
        let name: String?
        let imageUrl: String?
        let description: String?
    }

    let id: String
    let title: String?
    let oneLineIntro: String?
    let author: Author?
    let description: String?
    let genres: [String]?
    let likeCount: Int?
    let isLiked: Bool?
    let thumbnailUrl: String?
    let turnCount: Int?
    /// 형식이 어긋나도 상세 전체가 실패하지 않게 문자열로 받아 따로 읽습니다.
    let createdAt: String?
    let startSettings: [StartSetting]?
    let reachedEndings: [String]?
    let characters: [Character]?
    let isOwner: Bool?
    let visibility: String?

    var entity: StoryDetail {
        StoryDetail(
            id: id,
            title: title ?? "",
            oneLineIntro: oneLineIntro ?? "",
            authorNickname: author?.nickname.nonBlank,
            description: description.nonBlank,
            genres: (genres ?? []).compactMap(\.nonBlank),
            thumbnailURL: thumbnailUrl.nonBlank,
            likeCount: max(0, likeCount ?? 0),
            isLiked: isLiked ?? false,
            turnCount: max(0, turnCount ?? 0),
            createdDate: createdAt.flatMap(ServerJSON.date(from:)).map(SeoulDate.dayString(from:)),
            startSettings: (startSettings ?? []).map { setting in
                StoryDetail.StartSetting(
                    id: setting.id,
                    name: setting.name ?? "",
                    startSituation: setting.startSituation ?? "",
                    endings: (setting.endings ?? []).compactMap { $0.name.nonBlank }
                )
            },
            reachedEndings: (reachedEndings ?? []).compactMap(\.nonBlank),
            characters: (characters ?? []).compactMap { character in
                guard let name = character.name.nonBlank else { return nil }
                return StoryDetail.Character(
                    name: name,
                    imageURL: character.imageUrl.nonBlank,
                    description: character.description.nonBlank
                )
            },
            isOwner: isOwner ?? false,
            visibility: visibility.flatMap(StoryDetail.Visibility.init(rawValue:))
        )
    }
}

extension Optional where Wrapped == String {
    /// 비었거나 공백뿐이면 `nil`입니다.
    fileprivate var nonBlank: String? {
        flatMap { $0.nonBlank }
    }
}

extension String {
    fileprivate var nonBlank: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
