import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 온보딩 화면입니다. 탭 바 없이 오리지널 스토리를 돌려보며 하나를 골라 채팅을 시작하거나 직접 만듭니다.
///
/// 로그인하지 않아도 보고 둘러보기로 건너뜁니다. 상세는 앱이 온보딩 스택에 쌓고 그 밖의 버튼은 앱이 온보딩을 마칩니다.
public struct StoryOnboardingScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var store: StoryOnboardingStore
    @State private var size: CGSize = .zero
    /// 헤더와 아래 버튼 자리의 높이입니다. 큰 글자에서 커져 캐러셀에 남는 높이를 줄입니다.
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    private let onOpenStory: (String) -> Void
    private let onChatStarted: (_ storyId: String, _ chatId: String) -> Void
    private let onCreate: () -> Void
    private let onOpenHome: (StoryOnboardingCompletion) -> Void
    private let onLoginRequired: (_ onSignedIn: @escaping @MainActor () -> Void) -> Void

    /// - Parameter onLoginRequired: 로그인 화면을 띄웁니다. 로그인과 동의를 마쳤을 때만 받은 일을 실행합니다.
    public init(
        store: StoryOnboardingStore,
        onOpenStory: @escaping (String) -> Void,
        onChatStarted: @escaping (_ storyId: String, _ chatId: String) -> Void,
        onCreate: @escaping () -> Void,
        onOpenHome: @escaping (StoryOnboardingCompletion) -> Void,
        onLoginRequired: @escaping (_ onSignedIn: @escaping @MainActor () -> Void) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.onOpenStory = onOpenStory
        self.onChatStarted = onChatStarted
        self.onCreate = onCreate
        self.onOpenHome = onOpenHome
        self.onLoginRequired = onLoginRequired
    }

    public var body: some View {
        let compactHeight = StoryOnboardingCarouselMetrics.compactCarouselHeight(
            containerWidth: size.width,
            textAreaHeight: StoryOnboardingCarouselMetrics.textAreaHeight(
                theme: theme,
                dynamicTypeSize: dynamicTypeSize
            ),
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        // 낮은 화면이거나 큰 글자로 캐러셀에 남는 높이가 모자라면 캐러셀 높이를 고정하고 화면을 세로로 스크롤합니다.
        let isCompact =
            size.height > 0
            && (size.height < theme.sizes.onboardingCompactScreenHeight
                || size.height - headerHeight - footerHeight < compactHeight)
        Group {
            if isCompact {
                ScrollView { content(carouselHeight: compactHeight) }
            } else {
                content(carouselHeight: nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
        .onGeometryChange(for: CGSize.self, of: \.size) { new in
            size = CGSize(width: new.width.isFinite ? new.width : 0, height: new.height.isFinite ? new.height : 0)
        }
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ManyakToolbarTextButton(StoryOnboardingText.browse) { store.send(.browse) }
                    .disabled(store.state.isStartingChat)
            }
        }
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .openStory(let storyId): onOpenStory(storyId)
                case .chatStarted(let storyId, let chatId): onChatStarted(storyId, chatId)
                case .openCreate: onCreate()
                case .openHome(let completion): onOpenHome(completion)
                case .loginRequired(let action): onLoginRequired { store.send(.signedIn(action)) }
                case .chatStartFailed: toast?.show(StoryOnboardingText.startChatFailed, length: .short)
                }
            }
        }
    }

    /// 헤더와 아래 버튼은 그대로 두고 캐러셀 자리만 단계에 따라 바꿉니다.
    private func content(carouselHeight: CGFloat?) -> some View {
        let state = store.state
        return VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
            carouselArea(state)
                .frame(maxWidth: .infinity)
                .frame(height: carouselHeight)
                .frame(maxHeight: carouselHeight == nil ? .infinity : nil)
            footer(state)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }
        }
    }

    private func footer(_ state: StoryOnboardingState) -> some View {
        VStack(spacing: theme.spacing.inline) {
            ManyakButton(StoryOnboardingText.startChat, isInProgress: state.isStartingChat, fillsWidth: true) {
                store.send(.startChat)
            }
            .disabled(state.selectedStory == nil)
            // 다른 화면의 하단 고정 버튼과 같은 유리 버튼입니다.
            .manyakGlassButtons()
            // 로그인한 뒤 채팅 생성에 실패해 남아 있으면 이미 회원입니다.
            if !store.isMember {
                ManyakTextButton(StoryOnboardingText.login, tone: .subtle) { store.send(.login) }
                    .disabled(state.isStartingChat)
            }
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.compact)
        .padding(.bottom, store.isMember ? theme.spacing.gutter : 0)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(StoryOnboardingText.title)
                .manyakTextStyle(theme.typography.headlineSmall)
                .foregroundStyle(theme.colors.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // 좁은 화면과 큰 글자에서는 버튼이 다음 줄로 내려갑니다.
            ManyakFlowLayout(horizontalSpacing: 0, verticalSpacing: 0) {
                Text(StoryOnboardingText.createPrompt)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(minHeight: theme.sizes.control)
                ManyakTextButton(StoryOnboardingText.create, tone: .brand) { store.send(.create) }
                    .disabled(store.state.isStartingChat)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.compact)
    }

    private func carouselArea(_ state: StoryOnboardingState) -> some View {
        ZStack {
            switch state.phase {
            case .loading:
                StoryOnboardingCarouselFrame { metrics in StoryOnboardingSkeleton(metrics: metrics) }
                    .transition(.opacity)
            case .failed:
                ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
                    .transition(.opacity)
            case .empty:
                ManyakContentUnavailableView(StoryOnboardingText.empty)
                    .transition(.opacity)
            case .ready:
                StoryOnboardingCarouselFrame { metrics in
                    StoryOnboardingCarousel(
                        stories: state.stories,
                        metrics: metrics,
                        isLocked: state.isStartingChat,
                        onSelect: { store.send(.select(index: $0)) },
                        onOpen: { store.send(.openStory(index: $0, source: $1)) }
                    )
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: Double(theme.motion.listItemEnterMillis) / 1000), value: state.phase)
    }
}
