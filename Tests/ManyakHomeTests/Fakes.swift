import Foundation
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

/// 검색 페이지 대역입니다. 호출마다 받은 검색어와 커서를 남기고 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeSearchPages: StorySearchPages {
    let calls = PendingCalls<StoryPage>()
    private let received = Mutex<[SearchCall]>([])

    struct SearchCall: Equatable {
        let query: String
        let cursor: String?
    }

    var requests: [SearchCall] {
        received.withLock { $0 }
    }

    func searchPage(query: String, after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
        received.withLock { $0.append(SearchCall(query: query, cursor: cursor)) }
        return try await calls.call()
    }
}

final class FakeGenres: FeaturedGenreList {
    let result: DomainResult<[String]>
    private let calls = Mutex(0)

    init(result: DomainResult<[String]>) {
        self.result = result
    }

    var callCount: Int {
        calls.withLock { $0 }
    }

    func featuredGenres() async throws(CancellationError) -> DomainResult<[String]> {
        calls.withLock { $0 += 1 }
        return result
    }
}

/// 테스트마다 비어 있는 UserDefaults suite입니다.
func makeDefaults() -> UserDefaults {
    let name = "test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name) ?? UserDefaults()
    defaults.removePersistentDomain(forName: name)
    return defaults
}

final class FakeHomeSections: HomeSectionsSource {
    let calls = PendingCalls<[HomeSection]>()

    func homeSections() async throws(CancellationError) -> DomainResult<[HomeSection]> {
        try await calls.call()
    }
}

func section(_ index: Int, stories: [StorySummary], id: String? = nil) -> HomeSection {
    HomeSection(serverId: id, name: "섹션\(index)", stories: stories, position: index)
}
