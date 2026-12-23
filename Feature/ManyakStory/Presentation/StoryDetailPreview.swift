import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation
import SwiftUI

#if DEBUG
    private struct PreviewStoryDetails: StoryDetailSource {
        var thumbnailURL: String?
        var isOwner = true
        var isLiked = false

        /// 하단 막대 뒤로 그림이 지나가는 모양을 보도록 상황 설명 사이에 장면 그림을 둡니다.
        private static let situationWithScene =
            "막차가 멈추고 문이 열렸다.\n\n[[https://dev-cdn.manyak.app/scenes/originals/"
            + "cca6358a-0ef3-4709-88d1-100b9faeeca8/01-프롤로그1-막차의빈자리_378b6ed5.webp]]\n\n객실 안은 조용했다."

        /// `-storyPreviewCharacters <수>`로 인물 수를 정합니다. 둘 이상이면 썸네일 줄이 보입니다.
        private static var characters: [StoryDetail.Character] {
            let count = max(1, UserDefaults.standard.integer(forKey: "storyPreviewCharacters"))
            return (1...count).map { StoryDetail.Character(name: "인물 \($0)", imageURL: nil, description: "인물 소개") }
        }

        func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail> {
            try await debugPreviewLoadDelay()
            return .success(
                StoryDetail(
                    id: id,
                    title: "미리보기 스토리",
                    oneLineIntro: "한 줄 소개입니다",
                    authorNickname: "마냑",
                    description: "주요 내용입니다",
                    genres: ["판타지", "로맨스"],
                    thumbnailURL: thumbnailURL,
                    likeCount: 1_234,
                    isLiked: isLiked,
                    turnCount: 56,
                    createdDate: "2026-11-30",
                    startSettings: [
                        StoryDetail.StartSetting(
                            id: "a",
                            name: "첫 상황",
                            startSituation: thumbnailURL == nil ? "상황 설명" : Self.situationWithScene,
                            endings: ["엔딩"]
                        ),
                        StoryDetail.StartSetting(id: "b", name: "두 번째 상황", startSituation: "상황 설명", endings: []),
                    ],
                    reachedEndings: ["엔딩"],
                    characters: Self.characters,
                    isOwner: isOwner,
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
        var personas: [Persona]? = [
            Persona(id: "p1", name: "나", description: ""),
            Persona(id: "p2", name: "탐정 지망생", description: ""),
        ]
        var createdPersona: CreatedPersona?

        func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]> {
            .success(personas ?? [])
        }

        func consumeCreatedPersona() {
            createdPersona = nil
        }
    }

    private struct PreviewActions: StoryLiking, StoryDeletion, StoryReporting, ChatStarter, AuthorBlocking {
        func blockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func unblockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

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

    /// 스토리 상세 확인용 화면입니다. 서버 없이 앞 화면 위에 쌓인 상세를 띄웁니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-storyPreviewCover YES`면 dev CDN 표지를, `-storyPreviewOwner NO`면 남의 스토리(좋아요 버튼 있음)를,
    /// `-storyPreviewLiked YES`면 좋아요를 누른 상태를 보입니다. 상세는 `-previewLoadDelay`만큼 늦게 받습니다. 앱이 `chat`을 넘기면 시작한 채팅방을 같은 스택에 쌓습니다.
    public struct StoryDetailPreviewScreen<Chat: View>: View {
        @State private var path = ["preview"]
        private let chat: (String) -> Chat

        public init(@ViewBuilder chat: @escaping (_ chatId: String) -> Chat) {
            self.chat = chat
        }

        public var body: some View {
            let defaults = UserDefaults.standard
            NavigationStack(path: $path) {
                Color.clear
                    .navigationTitle("탐색")
                    .navigationDestination(for: String.self) { id in
                        if id.hasPrefix(Self.chatPrefix) {
                            chat(String(id.dropFirst(Self.chatPrefix.count)))
                        } else {
                            detail(id, defaults: defaults)
                        }
                    }
            }
        }

        private static var chatPrefix: String { "chat:" }

        private func detail(_ id: String, defaults: UserDefaults) -> some View {
            StoryDetailScreen(
                store: StoryDetailStore(
                    storyId: id,
                    details: PreviewStoryDetails(
                        thumbnailURL: defaults.bool(forKey: "storyPreviewCover")
                            ? "https://dev-cdn.manyak.app/thumbnails/originals/"
                                + "cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83.webp" : nil,
                        isOwner: defaults.object(forKey: "storyPreviewOwner") == nil
                            || defaults.bool(forKey: "storyPreviewOwner"),
                        isLiked: defaults.bool(forKey: "storyPreviewLiked")
                    ),
                    likes: PreviewActions(),
                    deletion: PreviewActions(),
                    authorBlocks: PreviewActions(),
                    reports: StoryReportSubmitter(
                        reports: PreviewActions(),
                        analytics: PreviewAnalytics(),
                        crashes: PreviewAnalytics(),
                        showToast: { _ in }
                    ),
                    personas: PreviewPersonas(),
                    chats: PreviewActions(),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock(),
                    isMember: { true }
                ),
                onEdit: { _ in },
                onDeleted: {},
                onAuthorBlocked: {},
                onOpenChat: { path.append(Self.chatPrefix + $0) },
                onCreatePersona: {},
                onLoginRequired: { $0() }
            )
            .toolbarRole(.editor)
        }
    }

    extension StoryDetailPreviewScreen where Chat == EmptyView {
        public init() {
            self.init { _ in EmptyView() }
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
                    authorBlocks: PreviewActions(),
                    reports: StoryReportSubmitter(
                        reports: PreviewActions(),
                        analytics: PreviewAnalytics(),
                        crashes: PreviewAnalytics(),
                        showToast: { _ in }
                    ),
                    personas: PreviewPersonas(),
                    chats: PreviewActions(),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock(),
                    isMember: { true }
                ),
                onEdit: { _ in },
                onDeleted: {},
                onAuthorBlocked: {},
                onOpenChat: { _ in },
                onCreatePersona: {},
                onLoginRequired: { $0() }
            )
        }
        .manyakTheme()
    }
#endif
