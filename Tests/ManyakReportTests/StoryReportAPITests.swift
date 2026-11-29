import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakReport

@Suite("신고 요청")
struct StoryReportAPITests {
    private func body(of request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("인증된 POST로 사유 이름과 상세를 보내고 본문 없는 201을 성공으로 받는다")
    func sendsReport() async throws {
        let stub = HTTPStub { _ in .init(status: 201) }

        let result = try await makeReportAPI(stub).report(
            StoryReportSubmission(storyId: "story-1", reason: .inappropriate, detail: "상세")
        )

        #expect(throws: Never.self) { try result.get() }
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://dev-api.manyak.app/api/v1/stories/story-1/reports")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        let json = try body(of: request)
        #expect(json["reason"] as? String == "INAPPROPRIATE")
        #expect(json["detail"] as? String == "상세")
    }

    @Test("작성하지 않은 상세는 null로 보낸다")
    func sendsNullDetail() async throws {
        let stub = HTTPStub { _ in .init(status: 201) }

        _ = try await makeReportAPI(stub).report(StoryReportSubmission(storyId: "story-1", reason: .spam, detail: nil))

        let json = try body(of: try #require(stub.requests.first))
        #expect(json["reason"] as? String == "SPAM")
        #expect(json["detail"] is NSNull)
    }

    @Test(
        "400, 403과 404는 성공으로 처리하지 않는다",
        arguments: [
            (400, "BAD_REQUEST", DomainError.server(status: 400, code: "BAD_REQUEST", requestId: nil)),
            (403, "FORBIDDEN", .accountSuspended),
            (404, "NOT_FOUND", .server(status: 404, code: "NOT_FOUND", requestId: nil)),
        ]
    )
    func mapsFailures(status: Int, code: String, expected: DomainError) async throws {
        let stub = HTTPStub { _ in .json(#"{"status":\#(status),"code":"\#(code)"}"#, status: status) }

        let result = try await makeReportAPI(stub).report(
            StoryReportSubmission(storyId: "story-1", reason: .etc, detail: nil)
        )

        #expect(result.failure == expected)
    }
}

extension Result {
    fileprivate var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
