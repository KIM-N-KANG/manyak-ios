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

/// 간편 제작 서버 초안 상세입니다.
struct ServerDraftDetail: Equatable, Sendable {
    enum Content: Equatable, Sendable {
        case keyword(KeywordDraftSnapshot)
        /// 연결한 생성 요청이 완료가 아니면 `generation`이 `nil`입니다.
        case story(StoryDraftPayload, generation: StorylineGeneration?)
        /// 일반 제작이거나 다른 스키마 버전, 해석하지 못한 payload입니다. 다시 쓰면 모르는 필드를 지우므로 열지 않습니다.
        case unreadable
    }

    let version: Int64
    let content: Content
}

/// 서버 초안 저장 본문입니다. 간편 제작은 제목과 표지 없이 보내고 기준 version이 없으면 키를 뺍니다.
struct SimpleDraftSaveBody: Encodable, Sendable {
    enum Payload: Encodable, Sendable {
        case keyword(KeywordDraftSnapshot)
        case story(StoryDraftPayload)

        func encode(to encoder: any Encoder) throws {
            switch self {
            case .keyword(let snapshot): try snapshot.encode(to: encoder)
            case .story(let payload): try payload.encode(to: encoder)
            }
        }
    }

    let mode = "SIMPLE"
    let stage: String
    let schemaVersion = 1
    let payload: Payload
    let baseVersion: Int64?
    let oneLineIntro: String?
    let generationRequestId: String?

    static func keyword(_ snapshot: KeywordDraftSnapshot, baseVersion: Int64?) -> Self {
        Self(
            stage: "KEYWORD_DRAFT",
            payload: .keyword(snapshot),
            baseVersion: baseVersion,
            oneLineIntro: nil,
            generationRequestId: nil
        )
    }

    static func story(_ payload: StoryDraftPayload, generation: StorylineGeneration, baseVersion: Int64?) -> Self {
        Self(
            stage: "STORY_DRAFT",
            payload: .story(payload),
            baseVersion: baseVersion,
            oneLineIntro: payload.selectedStoryline(in: generation).nonBlank,
            generationRequestId: payload.generationRequest.requestId
        )
    }

    func withoutBaseVersion() -> Self {
        Self(
            stage: stage,
            payload: payload,
            baseVersion: nil,
            oneLineIntro: oneLineIntro,
            generationRequestId: generationRequestId
        )
    }
}

/// 회원의 서버 초안 요청입니다. 목록과 삭제는 제작 탭, 상세와 저장은 제작 화면이 씁니다.
protocol ServerDraftList: Sendable {
    func draftCards() async throws(CancellationError) -> DomainResult<[ServerDraftCard]>
    func deleteDraft(id: String) async throws(CancellationError) -> DomainResult<Void>
    /// 없거나 다른 회원의 초안이면 404 실패입니다.
    func draft(id: String) async throws(CancellationError) -> DomainResult<ServerDraftDetail>
    /// 저장한 초안의 version입니다.
    func saveDraft(id: String, body: SimpleDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64>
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

    func draft(id: String) async throws(CancellationError) -> DomainResult<ServerDraftDetail> {
        try await client.send(HTTPRequest(.get, "users/me/story-drafts/\(id)"), decoding: DraftDetailDTO.self)
            .map(\.detail)
    }

    func saveDraft(id: String, body: SimpleDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64> {
        try await client.send(
            HTTPRequest(.put, "users/me/story-drafts/\(id)", body: body),
            decoding: SavedDraftDTO.self
        )
        .map(\.version)
    }
}

struct SavedDraftDTO: Decodable, Sendable {
    let version: Int64
}

/// `GET users/me/story-drafts/{draftId}`의 응답입니다. 간편 제작 payload v1만 엽니다.
struct DraftDetailDTO: Decodable, Sendable {
    let detail: ServerDraftDetail

    private enum CodingKeys: String, CodingKey {
        case version, mode, stage, schemaVersion, payload, generation
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let version = try container.decode(Int64.self, forKey: .version)
        let mode = try? container.decodeIfPresent(String.self, forKey: .mode)
        let schemaVersion = try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)
        let stage = try? container.decodeIfPresent(String.self, forKey: .stage)
        let content: ServerDraftDetail.Content
        switch (mode, schemaVersion, stage) {
        case ("SIMPLE", 1, "KEYWORD_DRAFT"):
            content =
                (try? container.decode(KeywordDraftSnapshot.self, forKey: .payload)).map(
                    ServerDraftDetail.Content.keyword
                ) ?? .unreadable
        case ("SIMPLE", 1, "STORY_DRAFT"):
            if let payload = try? container.decode(StoryDraftPayload.self, forKey: .payload) {
                let status = (try? container.decodeIfPresent(CreationStatusDTO.self, forKey: .generation))??.status
                let generation: StorylineGeneration? =
                    if case .storylines(let result) = status { result } else { nil }
                content = .story(payload, generation: generation)
            } else {
                content = .unreadable
            }
        default:
            content = .unreadable
        }
        detail = ServerDraftDetail(version: version, content: content)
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
