import ManyakAnalytics
import ManyakCommon
import ManyakTesting
import Synchronization

@testable import ManyakHome

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    var names: [String] {
        events.map(\.name)
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

/// Store가 내보낸 Effect를 도착 순서대로 모읍니다.
@MainActor
final class CollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}

/// 탐색 페이지 대역입니다. 호출마다 받은 커서를 남기고 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeExplorePages: ExploreStoryPages {
    let calls = PendingCalls<StoryPage>()
    private let received = Mutex<[String?]>([])

    var cursors: [String?] {
        received.withLock { $0 }
    }

    func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
        received.withLock { $0.append(cursor) }
        return try await calls.call()
    }
}

func story(_ index: Int, isOriginal: Bool = false) -> StorySummary {
    StorySummary(
        id: "s\(index)",
        title: "제목\(index)",
        oneLineIntro: "소개\(index)",
        genres: ["판타지"],
        thumbnailURL: "https://cdn.example.com/\(index).webp",
        isOriginal: isOriginal,
        turnCount: index,
        likeCount: 0,
        authorNickname: nil
    )
}

func page(_ range: ClosedRange<Int>, next: String?) -> StoryPage {
    StoryPage(items: range.map { story($0) }, nextCursor: next)
}
