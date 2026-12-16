#if DEBUG
    import ManyakCommon
    import ManyakOnboarding
    import SwiftUI

    /// 온보딩을 서버 없이 띄웁니다. 오리지널 스토리 다섯 편을 돌려 보고 채팅 시작은 끝나지 않습니다.
    struct OnboardingPreview: View {
        var body: some View {
            NavigationStack {
                StoryOnboardingScreen(
                    store: StoryOnboardingStore(
                        stories: PreviewOriginals(),
                        chats: PreviewChats(),
                        analytics: PreviewAnalytics(),
                        clock: SystemClock(),
                        isMember: { false }
                    ),
                    onOpenStory: { _ in },
                    onChatStarted: { _, _ in },
                    onCreate: {},
                    onOpenHome: { _ in },
                    onLoginRequired: { $0() }
                )
            }
        }

        private struct PreviewOriginals: PopularOriginalStories {
            func popularOriginals() async throws(CancellationError) -> DomainResult<[StorySummary]> {
                try await debugPreviewLoadDelay()
                return .success(PreviewStories.items(prefix: "onboarding", count: 5))
            }
        }

        private struct PreviewChats: ChatStarter {
            func startChat(
                storyId: String,
                startSettingId: String?,
                personaId: String?
            ) async throws(CancellationError) -> DomainResult<String> {
                do {
                    try await Task.sleep(for: .seconds(86_400))
                } catch {
                    throw CancellationError()
                }
                return .failure(.network)
            }
        }
    }
#endif
