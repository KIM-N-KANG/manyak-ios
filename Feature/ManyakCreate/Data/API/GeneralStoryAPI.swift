import Foundation
import ManyakCommon
import ManyakNetwork

/// 업로드할 자리를 받은 결과입니다.
struct ImagePresign: Decodable, Equatable, Sendable {
    let uploadUrl: String
    let objectKey: String
}

/// 일반 제작 이미지 업로드와 등록 요청입니다.
protocol GeneralStoryRequests: Sendable {
    /// 신규 제작의 업로드 주소를 받습니다. JPEG만 올립니다.
    func presign(
        kind: GeneralImageKind,
        contentLength: Int
    ) async throws(CancellationError) -> DomainResult<ImagePresign>
    /// 받은 주소에 인증과 공통 헤더 없이 올립니다.
    func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void>
    /// 등록을 요청합니다. 접수되면 검수할 제출본 ID입니다.
    func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String>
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

    private init(payload: LenientJSON, title: String?, oneLineIntro: String?, thumbnailObjectKey: String?) {
        self.payload = payload
        baseVersion = nil
        self.title = title
        self.oneLineIntro = oneLineIntro
        self.thumbnailObjectKey = thumbnailObjectKey
    }

    func withoutBaseVersion() -> Self {
        Self(payload: payload, title: title, oneLineIntro: oneLineIntro, thumbnailObjectKey: thumbnailObjectKey)
    }
}

struct GeneralStoryAPI: GeneralStoryRequests {
    /// 등록 요청은 응답 유실을 자동 재전송하지 않으므로 기다림을 넉넉히 둡니다.
    static let registerTimeout = Duration.seconds(90)
    static let uploadTimeout: TimeInterval = 90

    private let client: AuthorizedHTTPClient
    private let uploadSession: URLSession

    init(client: AuthorizedHTTPClient, uploadSession: URLSession = Self.makeUploadSession()) {
        self.client = client
        self.uploadSession = uploadSession
    }

    /// 서명 주소의 호스트로 앱의 헤더와 쿠키가 가지 않게 공용 클라이언트와 다른 세션을 씁니다.
    static func makeUploadSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = uploadTimeout
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    func presign(
        kind: GeneralImageKind,
        contentLength: Int
    ) async throws(CancellationError) -> DomainResult<ImagePresign> {
        try await client.send(
            HTTPRequest(
                .post,
                "stories/images/presign",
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
        do {
            let (_, response) = try await uploadSession.upload(for: request, from: data)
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

    private struct PresignBody: Encodable, Sendable {
        let kind: String
        let contentType: String
        let contentLength: Int
    }

    private struct AcceptedDTO: Decodable, Sendable {
        let submissionId: String
    }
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
