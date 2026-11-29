import ManyakAnalytics
import ManyakCommon

/// 스토리 카드 이벤트의 `section`입니다. 제작 탭의 `created`는 제작 기능이 보냅니다.
enum StoryCardSection: String {
    case original
    case explore
    case search
}

extension AnalyticsEvent {
    /// 홈 탭 진입입니다. 앱은 홈과 제작 탭을 `section`으로 나눕니다.
    static let storyListViewed = AnalyticsEvent("client_storyList_viewed", ["section": .string("original")])
    /// 홈의 첫 조회 실패 화면이 보였습니다. 새로고침 실패는 보내지 않습니다.
    static let storyListLoadErrorShown = AnalyticsEvent(
        "client_storyList_loadError_shown",
        ["section": .string("original")]
    )

    static func storyCardClicked(storyId: String, position: Int, section: StoryCardSection) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_clicked",
            ["story_id": .string(storyId), "position": .int(position), "section": .string(section.rawValue)]
        )
    }

    static func storyCardImpressed(storyId: String, position: Int, section: StoryCardSection) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_impressed",
            ["story_id": .string(storyId), "position": .int(position), "section": .string(section.rawValue)]
        )
    }
}

/// 같은 카드의 노출을 30초 안에 다시 세지 않습니다. 화면 하나가 하나씩 가집니다.
/// 키는 보통 스토리 ID이고, 한 화면에 같은 스토리가 여러 번 나오는 홈은 섹션 ID를 앞에 붙입니다.
struct StoryImpressions {
    static let window = Duration.seconds(30)

    private let clock: any AppClock
    private var lastRecorded: [String: ContinuousClock.Instant] = [:]

    init(clock: any AppClock) {
        self.clock = clock
    }

    mutating func shouldRecord(_ key: String) -> Bool {
        let now = clock.continuousNow()
        if let last = lastRecorded[key], now < last.advanced(by: Self.window) { return false }
        lastRecorded[key] = now
        return true
    }
}
