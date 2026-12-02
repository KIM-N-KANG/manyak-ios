import Foundation
import ManyakCommon
import ManyakNetwork

public struct StorylineAPI: StorylineRequests {
    /// 서버가 AI 응답을 90초까지 기다린 뒤 502로 답하므로 세션 기본값 60초로는 서버가 만드는 중에 끊깁니다.
    /// 서버의 502를 받을 수 있게 그보다 넉넉히 둡니다.
    static let generationTimeout = Duration.seconds(120)

    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func generate(
        _ command: StorylineGenerationCommand
    ) async throws(CancellationError) -> DomainResult<StorylineGeneration> {
        try await client.send(
            HTTPRequest(
                .post,
                "stories/simple/storylines",
                body: GenerationRequestDTO(command),
                timeout: Self.generationTimeout
            ),
            decoding: StorylineGeneration.self
        )
    }

    public func creationStatus(
        requestId: String
    ) async throws(CancellationError) -> DomainResult<CreationRequestStatus> {
        try await client.send(
            HTTPRequest(.get, "stories/simple/creation-requests/\(requestId)"),
            decoding: CreationStatusDTO.self
        )
        .flatMap { dto in dto.status.map(DomainResult.success) ?? .failure(.serialization) }
    }

    public func rate(
        storylineId: Int64,
        rating: StorylineRating?
    ) async throws(CancellationError) -> DomainResult<Void> {
        let path = "stories/simple/storylines/\(storylineId)/rating"
        guard let rating else { return try await client.send(HTTPRequest(.delete, path)) }
        return try await client.send(HTTPRequest(.put, path, body: RatingBody(rating: rating.rawValue)))
    }
}

/// 생성 요청 본문입니다. 비운 이름, 성별과 첫 생성의 부모 ID는 키를 빼고 배열과 재생성 여부는 늘 보냅니다.
struct GenerationRequestDTO: Encodable, Sendable {
    struct Character: Encodable, Sendable {
        let name: String?
        let gender: String?
        let featureTagIds: [Int64]
        let customTags: [String]
    }

    let requestId: String
    let genreTagIds: [Int64]
    let customGenreTags: [String]
    let protagonist: Character
    let supportingCharacters: [Character]
    let parentCreationId: String?
    let isRegenerated: Bool

    init(_ command: StorylineGenerationCommand) {
        func character(_ value: StorylineGenerationCommand.Character) -> Character {
            Character(
                name: value.name,
                gender: value.gender?.rawValue,
                featureTagIds: value.featureTagIds,
                customTags: value.customTags
            )
        }
        requestId = command.requestId
        genreTagIds = command.genreTagIds
        customGenreTags = command.customGenreTags
        protagonist = character(command.protagonist)
        supportingCharacters = command.supportingCharacters.map(character)
        parentCreationId = command.parentCreationId
        isRegenerated = command.isRegenerated
    }
}

struct RatingBody: Encodable, Sendable {
    let rating: String
}

/// `GET stories/simple/creation-requests/{requestId}`의 응답입니다. 결과의 모양은 단계에 따라 다릅니다.
/// 모르는 단계나 상태, 결과 없는 완료는 `status`가 `nil`이고 계약 불일치로 봅니다.
struct CreationStatusDTO: Decodable, Sendable {
    private struct StoryResult: Decodable {
        let id: String
        let title: String?
    }

    let status: CreationRequestStatus?

    private enum CodingKeys: String, CodingKey {
        case stage, status, result
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stage = try container.decode(String.self, forKey: .stage)
        switch try container.decode(String.self, forKey: .status) {
        case "PENDING":
            status = .pending
        case "FAILED":
            status = .failed
        case "COMPLETED" where stage == "STORYLINE_GENERATION":
            status = (try? container.decodeIfPresent(StorylineGeneration.self, forKey: .result))
                .flatMap { $0 }.map(CreationRequestStatus.storylines)
        case "COMPLETED" where stage == "STORY_COMPLETION":
            status = (try? container.decodeIfPresent(StoryResult.self, forKey: .result))
                .flatMap { $0 }.map { .story(id: $0.id, title: $0.title ?? "") }
        default:
            status = nil
        }
    }
}
