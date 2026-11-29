import ManyakAnalytics
import ManyakCommon
import ManyakTesting
import Synchronization

@testable import ManyakStory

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
    turnCount: Int = 3
) -> StoryDetail {
    StoryDetail(
        id: id,
        title: "제목",
        oneLineIntro: "소개",
        authorNickname: "작가",
        description: "주요 내용",
        genres: ["판타지"],
        thumbnailURL: "https://cdn.example.com/cover.webp",
        likeCount: 2,
        isLiked: false,
        turnCount: turnCount,
        createdDate: "2026-11-30",
        startSettings: settings,
        reachedEndings: [],
        characters: characters,
        isOwner: false,
        visibility: .public
    )
}
