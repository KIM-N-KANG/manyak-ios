import Foundation
import ManyakCommon

/// 홈, 탐색과 검색이 함께 받는 목록 카드입니다. 제작 상태, 공개 범위와 제작일은 목록 화면이 쓰지 않아 읽지 않습니다.
struct StorySummaryDTO: Decodable, Sendable {
    struct Author: Decodable, Sendable {
        let nickname: String?
    }

    let id: String
    let thumbnailUrlSm: String?
    let title: String?
    let oneLineIntro: String?
    let genres: [String]?
    let author: Author?
    let turnCount: Int?
    let likeCount: Int?
    let isOriginal: Bool?

    var entity: StorySummary {
        StorySummary(
            id: id,
            title: title ?? "",
            oneLineIntro: oneLineIntro ?? "",
            genres: (genres ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            thumbnailURL: thumbnailUrlSm.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 },
            isOriginal: isOriginal ?? false,
            turnCount: turnCount ?? 0,
            likeCount: likeCount ?? 0,
            authorNickname: author?.nickname.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        )
    }
}

/// `GET stories/explore`와 `GET stories/search`의 응답입니다.
struct StoryPageDTO: Decodable, Sendable {
    let items: [StorySummaryDTO]
    let nextCursor: String?

    var entity: StoryPage {
        StoryPage(items: items.map(\.entity), nextCursor: nextCursor.flatMap { $0.isEmpty ? nil : $0 })
    }
}

/// `GET stories/genres` 응답 중 검색 화면이 쓰는 대표 장르입니다.
struct GenreCatalogDTO: Decodable, Sendable {
    struct Genre: Decodable, Sendable {
        let name: String
    }

    let featuredGenres: [Genre]?
}

/// `GET stories/home` 응답입니다.
struct StoryHomeDTO: Decodable, Sendable {
    struct Section: Decodable, Sendable {
        let id: String?
        let name: String?
        let items: [StorySummaryDTO]?
    }

    let sections: [Section]?

    var entity: [HomeSection] {
        (sections ?? []).enumerated().map { position, section in
            HomeSection(
                serverId: section.id,
                name: section.name ?? "",
                stories: (section.items ?? []).map(\.entity),
                position: position
            )
        }
    }
}
