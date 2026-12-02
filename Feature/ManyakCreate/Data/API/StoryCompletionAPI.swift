import Foundation
import ManyakCommon
import ManyakNetwork

/// 간편 제작 스토리 완성과 그 복구 조회입니다.
protocol StoryCompletionRequests: Sendable {
    func complete(_ command: StoryCompletionCommand) async throws(CancellationError) -> DomainResult<CompletedStory>
    func creationStatus(requestId: String) async throws(CancellationError) -> DomainResult<CreationRequestStatus>
}

struct StoryCompletionAPI: StoryCompletionRequests {
    private let client: AuthorizedHTTPClient

    init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    /// 서버가 AI 응답을 기다리는 동안 끊지 않도록 스토리라인 생성과 같은 시간을 둡니다.
    func complete(_ command: StoryCompletionCommand) async throws(CancellationError) -> DomainResult<CompletedStory> {
        try await client.send(
            HTTPRequest(.post, "stories/simple", body: command, timeout: StorylineAPI.generationTimeout),
            decoding: CompletedStoryDTO.self
        )
        .map { CompletedStory(id: $0.id, title: $0.title ?? "") }
    }

    func creationStatus(
        requestId: String
    ) async throws(CancellationError) -> DomainResult<CreationRequestStatus> {
        try await StorylineAPI(client: client).creationStatus(requestId: requestId)
    }
}

private struct CompletedStoryDTO: Decodable, Sendable {
    let id: String
    let title: String?
}
