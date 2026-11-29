import ManyakAnalytics
import ManyakCommon
import ManyakReport
import ManyakTesting
import Synchronization

@testable import ManyakStory

final class AnalyticsLog: AnalyticsTracking, CrashReporting {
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

    func setCrashKeys(_ keys: CrashKeys) {}

    func recordNonFatal(_ error: DomainError) {}
}

/// 좋아요 대역입니다. 보낸 값을 남기고 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeLikes: StoryLiking {
    let calls = PendingCalls<Void>()
    private let sent = Mutex<[Bool]>([])

    var requests: [Bool] {
        sent.withLock { $0 }
    }

    func setLiked(_ liked: Bool, storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        sent.withLock { $0.append(liked) }
        return try await calls.call()
    }
}

final class FakeDeletion: StoryDeletion {
    let calls = PendingCalls<Void>()

    func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await calls.call()
    }
}

struct FakeReports: StoryReporting {
    func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
        .success(())
    }
}

/// 상세 조회 대역입니다. 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeStoryDetails: StoryDetailSource {
    let calls = PendingCalls<StoryDetail>()

    func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail> {
        try await calls.call()
    }
}

let characterURL = "https://cdn.manyak.app/characters/originals/a.webp"
let sceneURL = "https://cdn.manyak.app/scenes/originals/s.webp"

func detail(
    id: String = "story-1",
    settings: [StoryDetail.StartSetting] = [
        StoryDetail.StartSetting(id: "set-1", name: "첫 상황", startSituation: "[[\(sceneURL)]]\n설명", endings: ["엔딩"]),
        StoryDetail.StartSetting(id: "set-2", name: "둘째 상황", startSituation: "설명", endings: []),
    ],
    characters: [StoryDetail.Character] = [StoryDetail.Character(name: "서린", imageURL: characterURL, description: nil)],
    turnCount: Int = 3,
    isOwner: Bool = false,
    isLiked: Bool = false,
    likeCount: Int = 2
) -> StoryDetail {
    StoryDetail(
        id: id,
        title: "제목",
        oneLineIntro: "소개",
        authorNickname: "작가",
        description: "주요 내용",
        genres: ["판타지"],
        thumbnailURL: "https://cdn.example.com/cover.webp",
        likeCount: likeCount,
        isLiked: isLiked,
        turnCount: turnCount,
        createdDate: "2026-11-30",
        startSettings: settings,
        reachedEndings: [],
        characters: characters,
        isOwner: isOwner,
        visibility: .public
    )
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
