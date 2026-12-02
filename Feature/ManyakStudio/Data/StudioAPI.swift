import Foundation
import ManyakCommon
import ManyakNetwork

public struct StudioAPI: StudioLists {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    /// 서버 기본 상한 100건을 그대로 받습니다.
    public func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]> {
        try await client.send(HTTPRequest(.get, "users/me/stories"), decoding: [StudioStoryDTO].self)
            .map { $0.map(\.entity) }
    }

    public func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]> {
        try await client.send(HTTPRequest(.get, "stories/submissions"), decoding: [SubmissionDTO].self)
            .map { items in
                items.compactMap(\.entity).enumerated().sorted { lhs, rhs in
                    switch (lhs.element.submittedAt, rhs.element.submittedAt) {
                    case (let left?, let right?) where left != right: left > right
                    case (.some, nil): true
                    case (nil, .some): false
                    default: lhs.offset < rhs.offset
                    }
                }
                .map(\.element)
            }
    }

    public func deleteSubmission(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.delete, "stories/submissions/\(id)"))
    }
}

struct StudioStoryDTO: Decodable, Sendable {
    let id: String
    let title: String?
    let thumbnailUrlSm: String?
    let oneLineIntro: String?
    let genres: [String]?
    let likeCount: Int?
    let turnCount: Int?
    let createdAt: String?
    let visibility: String?

    private var visibilityValue: StudioStory.Visibility? {
        switch visibility {
        case "PUBLIC": .public
        case "PRIVATE": .private
        default: nil
        }
    }

    var entity: StudioStory {
        StudioStory(
            id: id,
            title: title ?? "",
            oneLineIntro: oneLineIntro ?? "",
            genres: (genres ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            thumbnailURL: thumbnailUrlSm.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 },
            likeCount: likeCount ?? 0,
            turnCount: turnCount ?? 0,
            createdAt: createdAt.flatMap(ServerJSON.date(from:)),
            visibility: visibilityValue
        )
    }
}

/// `GET stories/submissions`의 항목입니다.
struct SubmissionDTO: Decodable, Sendable {
    struct Payload: Decodable, Sendable {
        let title: String?
        let thumbnailObjectKey: String?
        let thumbnailUrl: String?
    }

    struct Issue: Decodable, Sendable {
        let path: String?
    }

    let submissionId: String?
    let kind: String?
    let status: String?
    let storyId: String?
    let createdAt: String?
    let payload: Payload?
    let issues: [Issue]?
    let imageErrors: [Issue]?
    let errorCode: String?

    var entity: StorySubmission? {
        guard kind == "CREATE", storyId?.trimmingCharacters(in: .whitespaces).isEmpty ?? true,
            let submissionId, !submissionId.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        let status: StorySubmission.Status
        switch self.status {
        case "PENDING": status = .pending
        case "REJECTED": status = .rejected
        case "FAILED": status = .failed
        default: return nil
        }
        let hasCover = !(payload?.thumbnailObjectKey?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
        let issuePaths = (issues ?? []).compactMap(\.path).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let imagePaths = (imageErrors ?? []).compactMap(\.path)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return StorySubmission(
            id: submissionId,
            status: status,
            title: (payload?.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailURL: hasCover ? payload?.thumbnailUrl : nil,
            submittedAt: createdAt.flatMap(ServerJSON.date(from:)),
            issueCount: issuePaths.count + imagePaths.count,
            hasImageError: !imagePaths.isEmpty || (errorCode?.hasPrefix("IMAGE_") ?? false)
        )
    }
}
