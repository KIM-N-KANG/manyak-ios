import ManyakAnalytics

/// 상세를 연 계기입니다. 가운데 카드 자체를 눌렀는지, 카드의 "상세 보기"를 눌렀는지입니다.
public enum StoryOnboardingDetailSource: String, Sendable {
    case card
    case button
}

/// 온보딩을 마친 계기입니다. 앱이 이 값으로 메인 셸의 첫 탭과 스택을 정하고 완료 이벤트를 보냅니다.
public enum StoryOnboardingCompletion: Equatable, Sendable {
    /// 채팅 생성에 성공했습니다. 온보딩 위 상세에서 시작했으면 `fromDetail`입니다.
    case chat(storyId: String, chatId: String, fromDetail: Bool)
    case create
    /// 로그인하지 않고 둘러봅니다.
    case browse
    /// 온보딩에서 로그인만 했습니다.
    case login

    public var analyticsEvent: AnalyticsEvent {
        switch self {
        case .chat(let storyId, let chatId, let fromDetail):
            AnalyticsEvent(
                "client_storyOnboarding_completed",
                [
                    "action": .string("chat"),
                    "source": .string(fromDetail ? "storyDetail" : "carousel"),
                    "story_id": .string(storyId),
                    "chat_id": .string(chatId),
                ]
            )
        case .create:
            AnalyticsEvent("client_storyOnboarding_completed", ["action": .string("create")])
        case .browse:
            AnalyticsEvent("client_storyOnboarding_completed", ["action": .string("browse")])
        case .login:
            AnalyticsEvent("client_storyOnboarding_completed", ["action": .string("login")])
        }
    }
}

extension AnalyticsEvent {
    static let storyOnboardingViewed = AnalyticsEvent("client_storyOnboarding_viewed")
    static let storyOnboardingLoadErrorShown = AnalyticsEvent("client_storyOnboarding_loadError_shown")

    static func storyOnboardingCardImpressed(storyId: String, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyOnboarding_storyCard_impressed",
            ["story_id": .string(storyId), "position": .int(position)]
        )
    }

    static func storyOnboardingDetailClicked(
        storyId: String,
        position: Int,
        source: StoryOnboardingDetailSource
    ) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyOnboarding_detailButton_clicked",
            ["story_id": .string(storyId), "position": .int(position), "source": .string(source.rawValue)]
        )
    }

    static func storyOnboardingChatStartClicked(storyId: String, position: Int, browsedCount: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyOnboarding_chatStartButton_clicked",
            ["story_id": .string(storyId), "position": .int(position), "browsed_count": .int(browsedCount)]
        )
    }

    static func storyOnboardingChatStartErrorShown(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyOnboarding_chatStartError_shown", ["story_id": .string(storyId)])
    }

    static func storyOnboardingCreateClicked(browsedCount: Int) -> AnalyticsEvent {
        AnalyticsEvent("client_storyOnboarding_createButton_clicked", ["browsed_count": .int(browsedCount)])
    }
}
