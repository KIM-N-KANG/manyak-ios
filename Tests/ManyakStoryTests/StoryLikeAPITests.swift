import Foundation
import ManyakNetwork
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakStory

@Suite("좋아요 요청")
struct StoryLikeAPITests {
    @Test("누르면 POST, 취소하면 DELETE를 stories/{id}/like로 보낸다")
    func methodByState() async throws {
        let methods = Mutex<[String]>([])
        let stub = HTTPStub { request in
            #expect(request.url?.path() == "/api/v1/stories/story-1/like")
            methods.withLock { $0.append(request.httpMethod ?? "") }
            return HTTPStub.Response(status: 204)
        }
        let api = StoryLikeAPI(client: makeAuthorizedClient(stub))
        _ = try await api.setLiked(true, storyId: "story-1")
        _ = try await api.setLiked(false, storyId: "story-1")
        #expect(methods.withLock { $0 } == ["POST", "DELETE"])
    }
}
