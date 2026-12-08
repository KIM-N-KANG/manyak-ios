import Foundation
import ManyakCommon
import ManyakNetwork

/// 업로드할 자리를 받은 결과입니다.
struct ImagePresign: Decodable, Equatable, Sendable {
    let uploadUrl: String
    let objectKey: String
}

/// 수정 요청의 결과입니다. 응답 상태 코드로 나눕니다.
enum GeneralUpdateResult: Equatable, Sendable {
    /// 200. 검수 없이 바로 반영했습니다.
    case updated
    /// 202. 검수에 접수했습니다.
    case accepted(submissionId: String)
}

/// 일반 제작 이미지 업로드, 등록과 수정, 제출본 요청입니다.
protocol GeneralStoryRequests: Sendable {
    /// 업로드 주소를 받습니다. JPEG만 올립니다. 기존 스토리 수정이면 그 스토리 ID를 싣습니다.
    func presign(
        kind: GeneralImageKind,
        contentLength: Int,
        storyId: String?
    ) async throws(CancellationError) -> DomainResult<ImagePresign>
    /// 받은 주소에 인증과 공통 헤더 없이 올립니다.
    func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void>
    /// 등록을 요청합니다. 접수되면 검수할 제출본 ID입니다.
    func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String>
    /// 제출본의 입력과 검수 상태입니다. 검수 결과 조회도 이 요청을 씁니다.
    func submission(id: String) async throws(CancellationError) -> DomainResult<GeneralSubmission>
    /// 반려되거나 실패한 신규 제출본을 같은 ID로 다시 보냅니다. 접수되면 그 제출본 ID입니다.
    func resubmit(id: String, request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String>
    /// 소유 스토리의 수정 폼입니다.
    func editForm(storyId: String) async throws(CancellationError) -> DomainResult<GeneralEditForm>
    func update(
        storyId: String,
        patch: GeneralStoryPatch
    ) async throws(CancellationError) -> DomainResult<GeneralUpdateResult>
    /// 표지를 지웁니다. 수정 본문에 null로 싣지 않고 따로 지웁니다.
    func deleteCover(storyId: String) async throws(CancellationError) -> DomainResult<Void>
}

/// 일반 제작 서버 초안 요청입니다. 목록과 삭제는 간편 제작과 같은 `StoryDraftAPI`입니다.
protocol GeneralDraftRequests: Sendable {
    /// 없거나 다른 회원의 초안이면 404 실패입니다. 일반 제작 payload v1이 아니면 `serialization`입니다.
    func generalDraft(id: String) async throws(CancellationError) -> DomainResult<GeneralDraftDetail>
    /// 저장한 초안의 version입니다.
    func saveGeneralDraft(id: String, body: GeneralDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64>
}

struct GeneralDraftDetail: Equatable, Sendable {
    let version: Int64
    let payload: GeneralDraftPayload
}

/// 일반 제작 서버 초안 저장 본문입니다. 제목, 한 줄 소개와 표지는 제작 탭 카드에 씁니다.
struct GeneralDraftSaveBody: Encodable, Equatable, Sendable {
    let mode = "GENERAL"
    let stage = "GENERAL_DRAFT"
    let schemaVersion = 1
    let payload: LenientJSON
    let baseVersion: Int64?
    let title: String?
    let oneLineIntro: String?
    let thumbnailObjectKey: String?

    init(form: GeneralStoryForm, baseVersion: Int64?) {
        payload = GeneralDraftPayload.json(form)
        self.baseVersion = baseVersion
        title = form.title.trimmed.nonEmpty
        oneLineIntro = form.oneLineIntro.trimmed.nonEmpty
        thumbnailObjectKey = form.cover?.objectKey.nonEmpty
    }
}

struct GeneralStoryAPI: GeneralStoryRequests {
    /// 등록 요청은 응답 유실을 자동 재전송하지 않으므로 기다림을 넉넉히 둡니다.
    static let registerTimeout = Duration.seconds(90)
    static let uploadTimeout: TimeInterval = 90

    let client: AuthorizedHTTPClient

    /// 서명 주소의 호스트로 앱의 헤더와 쿠키가 가지 않게 공용 클라이언트와 다른 세션을 씁니다.
    /// 업로드는 드물어 올릴 때마다 만들고 끝나면 닫습니다.
    static func makeUploadSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = uploadTimeout
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    func presign(
        kind: GeneralImageKind,
        contentLength: Int,
        storyId: String?
    ) async throws(CancellationError) -> DomainResult<ImagePresign> {
        try await client.send(
            HTTPRequest(
                .post,
                storyId.map { "stories/\($0)/images/presign" } ?? "stories/images/presign",
                body: PresignBody(kind: kind.rawValue, contentType: "image/jpeg", contentLength: contentLength)
            ),
            decoding: ImagePresign.self
        )
    }

    func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void> {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.setValue(String(data.count), forHTTPHeaderField: "Content-Length")
        let session = Self.makeUploadSession()
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.upload(for: request, from: data)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (200..<300).contains(status)
                ? .success(()) : .failure(.server(status: status, code: nil, requestId: nil))
        } catch {
            if Task.isCancelled { throw CancellationError() }
            return .failure(.network)
        }
    }

    func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
        var http = HTTPRequest(.post, "stories/general", body: request)
        http.timeout = Self.registerTimeout
        return try await client.send(http, decoding: AcceptedDTO.self).map(\.submissionId)
    }

    func submission(id: String) async throws(CancellationError) -> DomainResult<GeneralSubmission> {
        try await client.send(HTTPRequest(.get, "stories/submissions/\(id)"), decoding: SubmissionDTO.self)
            .flatMap { dto in
                guard
                    let review = GeneralReview(
                        submissionId: dto.submissionId,
                        status: dto.status,
                        issues: dto.issues,
                        imageErrors: dto.imageErrors
                    )
                else { return .failure(.serialization) }
                return .success(
                    GeneralSubmission(
                        review: review,
                        storyId: dto.storyId,
                        content: dto.payload ?? GeneralStoryContent()
                    )
                )
            }
    }

    func resubmit(id: String, request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
        var http = HTTPRequest(.put, "stories/submissions/\(id)", body: request)
        http.timeout = Self.registerTimeout
        return try await client.send(http, decoding: AcceptedDTO.self).map(\.submissionId)
    }

    func editForm(storyId: String) async throws(CancellationError) -> DomainResult<GeneralEditForm> {
        try await client.send(HTTPRequest(.get, "stories/\(storyId)/edit"), decoding: EditFormDTO.self).map { dto in
            GeneralEditForm(
                content: dto.content,
                review: dto.submission.flatMap {
                    GeneralReview(
                        submissionId: $0.submissionId,
                        status: $0.status,
                        issues: $0.issues,
                        imageErrors: $0.imageErrors
                    )
                }
            )
        }
    }

    func update(
        storyId: String,
        patch: GeneralStoryPatch
    ) async throws(CancellationError) -> DomainResult<GeneralUpdateResult> {
        var http = HTTPRequest(.patch, "stories/\(storyId)", body: patch)
        http.timeout = Self.registerTimeout
        // 200은 바로 반영된 수정 폼, 202는 접수 응답입니다. 두 본문 모두 접수 ID 칸만 읽습니다.
        return try await client.sendWithStatus(http, decoding: UpdateDTO.self).flatMap { success in
            guard success.status == 202 else { return .success(.updated) }
            guard let submissionId = success.body.submissionId, !submissionId.isEmpty else {
                return .failure(.serialization)
            }
            return .success(.accepted(submissionId: submissionId))
        }
    }

    func deleteCover(storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.delete, "stories/\(storyId)/thumbnail"))
    }

    private struct PresignBody: Encodable, Sendable {
        let kind: String
        let contentType: String
        let contentLength: Int
    }

    private struct AcceptedDTO: Decodable, Sendable {
        let submissionId: String
    }

    private struct UpdateDTO: Decodable, Sendable {
        let submissionId: String?
    }
}

private struct SubmissionDTO: Decodable, Sendable {
    let submissionId: String?
    let storyId: String?
    let status: String?
    let payload: GeneralStoryContent?
    let issues: [GeneralReview.Issue]
    let imageErrors: [GeneralReview.ImageError]

    private enum Keys: String, CodingKey {
        case submissionId, storyId, status, payload, issues, imageErrors
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        submissionId = try? container.decodeIfPresent(String.self, forKey: .submissionId)
        storyId = try? container.decodeIfPresent(String.self, forKey: .storyId)
        status = try? container.decodeIfPresent(String.self, forKey: .status)
        payload = try? container.decodeIfPresent(GeneralStoryContent.self, forKey: .payload)
        issues = ((try? container.decodeIfPresent([IssueDTO].self, forKey: .issues)) ?? nil)?.map(\.issue) ?? []
        imageErrors =
            ((try? container.decodeIfPresent([ImageErrorDTO].self, forKey: .imageErrors)) ?? nil)?.map(\.error) ?? []
    }
}

/// 수정 폼은 스토리 입력 위에 수정 제출본 메타(`submission`)를 더한 모양입니다.
private struct EditFormDTO: Decodable, Sendable {
    let content: GeneralStoryContent
    let submission: SubmissionDTO?

    private enum Keys: String, CodingKey {
        case submission
    }

    init(from decoder: any Decoder) throws {
        content = try GeneralStoryContent(from: decoder)
        submission = try? decoder.container(keyedBy: Keys.self).decodeIfPresent(
            SubmissionDTO.self,
            forKey: .submission
        )
    }
}

private struct IssueDTO: Decodable, Sendable {
    let path: String?
    let reason: String?

    var issue: GeneralReview.Issue { GeneralReview.Issue(path: path ?? "", reason: reason ?? "") }
}

private struct ImageErrorDTO: Decodable, Sendable {
    let path: String?
    let errorCode: String?

    var error: GeneralReview.ImageError { GeneralReview.ImageError(path: path ?? "", errorCode: errorCode ?? "") }
}

extension StoryDraftAPI: GeneralDraftRequests {
    func generalDraft(id: String) async throws(CancellationError) -> DomainResult<GeneralDraftDetail> {
        try await client.send(HTTPRequest(.get, "users/me/story-drafts/\(id)"), decoding: GeneralDraftDetailDTO.self)
            .flatMap { dto in
                // 모르는 스키마를 읽어 다시 저장하면 그 버전의 필드가 지워지므로 열지 않습니다.
                guard dto.mode == "GENERAL", dto.schemaVersion == 1, let payload = dto.payload else {
                    return .failure(.serialization)
                }
                return .success(
                    GeneralDraftDetail(
                        version: dto.version,
                        payload: GeneralDraftPayload(json: payload, imageURLs: dto.imageUrls ?? [:])
                    )
                )
            }
    }

    func saveGeneralDraft(id: String, body: GeneralDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64>
    {
        try await client.send(
            HTTPRequest(.put, "users/me/story-drafts/\(id)", body: body),
            decoding: SavedDraftDTO.self
        )
        .map(\.version)
    }
}

private struct GeneralDraftDetailDTO: Decodable, Sendable {
    let version: Int64
    let mode: String?
    let schemaVersion: Int?
    let payload: LenientJSON?
    let imageUrls: [String: String]?
}
