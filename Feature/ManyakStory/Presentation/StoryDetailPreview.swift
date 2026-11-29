import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation
import SwiftUI

#if DEBUG
    private struct PreviewStoryDetails: StoryDetailSource {
        func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail> {
            .success(
                StoryDetail(
                    id: id,
                    title: "미리보기 스토리",
                    oneLineIntro: "한 줄 소개입니다",
                    authorNickname: "마냑",
                    description: "주요 내용입니다",
                    genres: ["판타지", "로맨스"],
                    thumbnailURL: nil,
                    likeCount: 1_234,
                    isLiked: false,
                    turnCount: 56,
                    createdDate: "2026-11-30",
                    startSettings: [
                        StoryDetail.StartSetting(id: "a", name: "첫 상황", startSituation: "상황 설명", endings: ["엔딩"])
                    ],
                    reachedEndings: ["엔딩"],
                    characters: [StoryDetail.Character(name: "서린", imageURL: nil, description: "인물 소개")],
                    isOwner: true,
                    visibility: .private
                )
            )
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking, CrashReporting {
        func track(_ event: AnalyticsEvent) {}
        func setCrashKeys(_ keys: CrashKeys) {}
        func recordNonFatal(_ error: DomainError) {}
    }

    @MainActor
    @Observable
    private final class PreviewPersonas: PersonaAccess {
        var personas: [Persona]? = [Persona(id: "p1", name: "나", description: "")]
        var createdPersona: CreatedPersona?

        func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]> {
            .success(personas ?? [])
        }

        func consumeCreatedPersona() {
            createdPersona = nil
        }
    }

    private struct PreviewActions: StoryLiking, StoryDeletion, StoryReporting, ChatStarter {
        func startChat(
            storyId: String,
            startSettingId: String?,
            personaId: String?
        ) async throws(CancellationError) -> DomainResult<String> {
            .success("chat")
        }

        func setLiked(_ liked: Bool, storyId: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }
    }

    #Preview {
        NavigationStack {
            StoryDetailScreen(
                store: StoryDetailStore(
                    storyId: "preview",
                    details: PreviewStoryDetails(),
                    likes: PreviewActions(),
                    deletion: PreviewActions(),
                    reports: StoryReportSubmitter(
                        reports: PreviewActions(),
                        analytics: PreviewAnalytics(),
                        crashes: PreviewAnalytics(),
                        showToast: { _ in }
                    ),
                    personas: PreviewPersonas(),
                    chats: PreviewActions(),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock()
                ),
                onEdit: { _ in },
                onDeleted: {},
                onOpenChat: { _ in },
                onCreatePersona: {}
            )
        }
        .manyakTheme()
    }
#endif
