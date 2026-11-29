import Foundation
import ManyakCommon
import ManyakNetwork

/// 서버 초안 목록 카드입니다. 간편 제작과 일반 제작이 함께 옵니다.
struct ServerDraftCard: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        case simple(keyword: Bool)
        case general
    }

    let draftId: String
    let mode: Mode
    let version: Int64
    let title: String?
    let oneLineIntro: String?
    let thumbnailURL: String?
    let createdAt: Date?
}

/// 회원의 서버 초안 요청입니다. 목록과 삭제는 제작 탭, 상세와 저장은 제작 화면이 씁니다.
protocol ServerDraftList: Sendable {
    func draftCards() async throws(CancellationError) -> DomainResult<[ServerDraftCard]>
    func deleteDraft(id: String) async throws(CancellationError) -> DomainResult<Void>
}

struct StoryDraftAPI: ServerDraftList {
    private let client: AuthorizedHTTPClient

    init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func draftCards() async throws(CancellationError) -> DomainResult<[ServerDraftCard]> {
        try await client.send(HTTPRequest(.get, "users/me/story-drafts"), decoding: [DraftCardDTO].self)
            .map { $0.compactMap(\.card) }
    }

    func deleteDraft(id: String) async throws(CancellationError) -> DomainResult<Void> {
        let result = try await client.send(HTTPRequest(.delete, "users/me/story-drafts/\(id)"))
        // 다른 곳에서 이미 지운 초안은 지우려던 결과와 같습니다.
        if case .failure(.server(404, _, _)) = result { return .success(()) }
        return result
    }
}

/// `GET users/me/story-drafts`의 항목입니다. 생성 요청 항목도 섞여 오므로 초안만 씁니다.
struct DraftCardDTO: Decodable, Sendable {
    let kind: String?
    let draftId: String?
    let mode: String?
    let stage: String?
    let version: Int64?
    let title: String?
    let oneLineIntro: String?
    let thumbnailUrl: String?
    let createdAt: String?

    var card: ServerDraftCard? {
        guard kind == "DRAFT", let draftId, !draftId.isEmpty, let version else { return nil }
        let mode: ServerDraftCard.Mode
        switch (self.mode, stage) {
        case ("SIMPLE", "KEYWORD_DRAFT"): mode = .simple(keyword: true)
        case ("SIMPLE", "STORY_DRAFT"): mode = .simple(keyword: false)
        case ("GENERAL", _): mode = .general
        default: return nil
        }
        return ServerDraftCard(
            draftId: draftId,
            mode: mode,
            version: version,
            title: title.nonBlank,
            oneLineIntro: oneLineIntro.nonBlank,
            thumbnailURL: thumbnailUrl.nonBlank,
            createdAt: createdAt.flatMap(ServerJSON.date(from:))
        )
    }
}

extension Optional where Wrapped == String {
    /// 앞뒤 공백을 뺀 값이 비면 `nil`입니다.
    var nonBlank: String? {
        guard let self, !self.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return self
    }
}
