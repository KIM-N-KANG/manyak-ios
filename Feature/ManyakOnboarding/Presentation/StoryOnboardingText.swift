import Foundation

/// 온보딩의 문구입니다.
enum StoryOnboardingText {
    static var title: String { String(localized: "story_onboarding_title", bundle: .module) }
    static var loading: String { String(localized: "story_onboarding_loading", bundle: .module) }
    static var createPrompt: String { String(localized: "story_onboarding_create_prompt", bundle: .module) }
    static var create: String { String(localized: "story_onboarding_create", bundle: .module) }
    static var browse: String { String(localized: "story_onboarding_browse", bundle: .module) }
    static var login: String { String(localized: "story_onboarding_login", bundle: .module) }
    static var detail: String { String(localized: "story_onboarding_detail", bundle: .module) }
    static var selectStory: String { String(localized: "story_onboarding_select_story", bundle: .module) }
    static var startChat: String { String(localized: "story_onboarding_start_chat", bundle: .module) }
    static var startChatFailed: String { String(localized: "story_onboarding_start_chat_failed", bundle: .module) }
    static var empty: String { String(localized: "story_onboarding_empty", bundle: .module) }
}
