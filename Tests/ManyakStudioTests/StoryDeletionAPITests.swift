import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakStudio

@Suite("스토리 삭제 요청")
struct StoryDeletionAPITests {
    @Test("DELETE stories/{id}를 보내고 404는 이미 지워진 것으로 성공, 403은 실패다")
    func mapsStatus() async throws {
        let statuses = Statuses([204, 404, 403])
        let stub = HTTPStub { request in
            #expect(request.httpMethod == "DELETE")
            #expect(request.url?.path() == "/api/v1/stories/story-1")
            return HTTPStub.Response(status: statuses.next())
        }
        let api = StoryDeletionAPI(client: makeAuthorizedClient(stub))
        #expect(try await api.deleteStory(id: "story-1").isSuccess)
        #expect(try await api.deleteStory(id: "story-1").isSuccess)
        #expect(try await !api.deleteStory(id: "story-1").isSuccess)
    }
}

extension Result {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
