import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakReport

@MainActor
@Suite("작성자 차단 요청")
struct AuthorBlockAPITests {
    private let changes = AuthorBlockChanges()

    /// 지금까지 받은 신호 수입니다. 밀린 신호는 하나로 합쳐지므로 0 아니면 1입니다.
    private func pendingSignals(_ stream: AsyncStream<Void>) async -> Int {
        let reader = Task {
            var count = 0
            for await _ in stream { count += 1 }
            return count
        }
        // 신호는 요청이 돌아오기 전에 이미 들어와 있으므로 취소해도 남은 신호를 먼저 받습니다.
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(20))
        reader.cancel()
        return await reader.value
    }

    @Test("인증된 POST로 차단하고 성공하면 목록에 알린다")
    func blocks() async throws {
        let stub = HTTPStub { _ in
            .json(#"{"blockId":"b1","nickname":"작가","profileImageUrl":null,"blockedAt":"2026-12-22T00:00:00Z"}"#)
        }
        let signals = changes.changes()

        let result = try await AuthorBlockAPI(
            client: makeAuthorizedClient(stub),
            requests: AuthorBlockRequests(changes: changes)
        )
        .blockAuthor(ofStory: "story-1")

        #expect(throws: Never.self) { try result.get() }
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://dev-api.manyak.app/api/v1/stories/story-1/author-block")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(await pendingSignals(signals) == 1)
    }

    @Test("DELETE로 해제하고 본문 없는 204를 성공으로 받아 목록에 알린다")
    func unblocks() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let signals = changes.changes()

        let result = try await AuthorBlockAPI(
            client: makeAuthorizedClient(stub),
            requests: AuthorBlockRequests(changes: changes)
        )
        .unblockAuthor(ofStory: "story-1")

        #expect(throws: Never.self) { try result.get() }
        #expect(stub.requests.first?.httpMethod == "DELETE")
        #expect(await pendingSignals(signals) == 1)
    }

    @Test("거절되면 코드를 그대로 올리고 목록에 알리지 않는다")
    func rejected() async throws {
        let stub = HTTPStub { _ in .json(#"{"status":400,"code":"AUTHOR_NOT_BLOCKABLE"}"#, status: 400) }
        let signals = changes.changes()

        let result = try await AuthorBlockAPI(
            client: makeAuthorizedClient(stub),
            requests: AuthorBlockRequests(changes: changes)
        )
        .blockAuthor(ofStory: "story-1")

        #expect(throws: DomainError.server(status: 400, code: "AUTHOR_NOT_BLOCKABLE", requestId: nil)) {
            try result.get()
        }
        #expect(await pendingSignals(signals) == 0)
    }
}
