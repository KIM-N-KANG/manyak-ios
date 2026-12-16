import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 간편 제작의 스토리라인 단계입니다. 생성 중에는 대기 화면을, 결과가 오면 세 스토리라인을 순번 탭으로 보이고
/// 평가, 다시 만들기, 선택하기를 둡니다.
///
/// 헤더는 시스템 내비게이션 바에 닫기 버튼과 제목을 두고 하단 버튼은 시스템 하단 막대에 둡니다.
public struct StorylineScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var store: StorylineStore
    @State private var isVisible = false
    private let onOpenAdditionalInfo: (String, Int) -> Void
    private let onRestartAtKeyword: (String) -> Void
    private let onClose: () -> Void

    public init(
        store: StorylineStore,
        onOpenAdditionalInfo: @escaping (String, Int) -> Void,
        onRestartAtKeyword: @escaping (String) -> Void,
        onClose: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.onOpenAdditionalInfo = onOpenAdditionalInfo
        self.onRestartAtKeyword = onRestartAtKeyword
        self.onClose = onClose
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            switch state.phase {
            case .restoring:
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loadFailed:
                ManyakLoadFailedView(message: CreateText.text("create_draft_load_failed")) {
                    store.send(.retryLoad)
                }
            case .generating:
                StorylineGeneratingView(delayHints: state.delayHints)
            case .loaded:
                StorylineResultView(state: state, showsKeywordsButton: dynamicTypeSize.isAccessibilitySize) {
                    store.send($0)
                }
            }
        }
        .manyakTopBar {
            // 생성 중과 결과가 같은 단계 표시를 이어 써서 결과가 와도 다시 채워지지 않습니다.
            if state.phase != .restoring, state.phase != .loadFailed {
                FunnelStepIndicator(current: 1, stepName: CreateText.text("create_step_storyline"))
            }
            if state.phase == .loaded {
                StorylineTabs(state: state) { store.send(.selectTab($0)) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
        .manyakBottomBar(isPresented: state.phase == .loaded) { footer(state) }
        .funnelNavigationBar(
            title: CreateText.text("create_title"),
            draftSave: FunnelDraftSave(status: state.draftSave.status, isEnabled: store.canSaveDraft) {
                store.send(.saveDraft)
            }
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
        .createExitConfirmation(
            warning: store.exitWarning,
            prompt: state.exitPrompt,
            onDismiss: { store.send(.dismissClose) },
            onLeave: { store.send(.confirmClose) }
        )
        .onEnterBackground { store.send(.enteredBackground) }
        .sheet(
            isPresented: Binding(
                get: { store.state.keywordsSheet != nil },
                set: { if !$0 { store.send(.dismissKeywords) } }
            )
        ) {
            SelectedKeywordsSheet(
                sheet: store.state.keywordsSheet ?? .loading,
                onRetry: { store.send(.retryKeywords) },
                onClose: { store.send(.dismissKeywords) }
            )
        }
        .createTutorial(store.tutorial, stage: .storyline, screen: isVisible ? state.tutorialScreen : nil) {
            store.tutorialGenres
        }
        .onAppear {
            isVisible = true
            store.send(.appeared)
            sendVisibility()
        }
        .onDisappear {
            isVisible = false
            sendVisibility()
        }
        .onChange(of: scenePhase) { sendVisibility() }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .openAdditionalInfo(let draftId, let index): onOpenAdditionalInfo(draftId, index)
                case .restartAtKeyword(let draftId, let notFound):
                    if notFound { toast?.show(CreateText.text("general_editor_draft_not_found")) }
                    onRestartAtKeyword(draftId)
                case .ratingSyncFailed: toast?.show(CreateText.text("create_storyline_rating_sync_failed"))
                case .draftNotice(let notice): toast?.show(notice.text)
                case .close: onClose()
                }
            }
        }
    }

    private func sendVisibility() {
        store.send(.visibilityChanged(isVisible: isVisible, isForeground: scenePhase == .active))
    }

    private func footer(_ state: StorylineState) -> some View {
        // 접근성 글자 크기에서는 버튼 문구가 몇 글자씩 꺾이지 않게 세로로 쌓고, 막대가 본문을 덮지 않게
        // 키워드 보기는 본문 끝으로 옮깁니다. 키워드 보기는 막대 가운데에 둡니다.
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        let buttons =
            isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        return VStack(spacing: theme.spacing.compact) {
            if state.keywordCount > 0, !isAccessibilitySize {
                KeywordsButton(count: state.keywordCount) { store.send(.showKeywords) }
                    .frame(maxWidth: .infinity)
            }
            buttons {
                ManyakButton(CreateText.text("create_cta_regenerate"), role: .neutral, fillsWidth: true) {
                    store.send(.regenerate)
                }
                ManyakButton(CreateText.text("create_cta_select_storyline"), fillsWidth: true) {
                    store.send(.select)
                }
                .disabled(!state.canSelect)
            }
        }
    }
}

/// 생성 결과입니다. 제목, 순번 탭, 고른 스토리라인 본문과 평가, 실패나 빈 결과 안내 순서입니다.
private struct StorylineResultView: View {
    @Environment(\.manyakTheme) private var theme
    let state: StorylineState
    let showsKeywordsButton: Bool
    let onIntent: (StorylineIntent) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    title
                        .id(ScrollTarget.top)
                    content
                }
            }
            .onChange(of: state.activeIndex) {
                proxy.scrollTo(ScrollTarget.top, anchor: .top)
            }
            #if DEBUG
                // 고정 줄 뒤의 스크롤 페이드를 누르기 도구 없이 캡처하도록 `-debugScrollAtEnd YES`면 끝까지 내려 엽니다.
                .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "debugScrollAtEnd") ? .bottom : nil)
            #endif
        }
    }

    private enum ScrollTarget: Hashable {
        case top
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(CreateText.text("create_storyline_title"))
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            Text(CreateText.text("create_storyline_description"))
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.gutter)
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            if let storyline = state.activeStoryline {
                ManyakEmphasizedText(storyline.storyline, style: theme.typography.bodyReading)
                    .foregroundStyle(theme.colors.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                HStack(spacing: theme.spacing.compact) {
                    Spacer(minLength: 0)
                    RatingButton(
                        rating: .good,
                        isActive: state.ratings[storyline.id] == .good
                    ) { onIntent(.toggleRating(.good)) }
                    RatingButton(
                        rating: .bad,
                        isActive: state.ratings[storyline.id] == .bad
                    ) { onIntent(.toggleRating(.bad)) }
                }
            }
            if state.hasGenerationError {
                Text(
                    CreateText.text(
                        key: state.storylines.isEmpty
                            ? "create_storyline_error_generate" : "create_storyline_error_regenerate"
                    )
                )
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textDanger)
            } else if state.storylines.isEmpty {
                Text(CreateText.text("create_storyline_empty"))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            if showsKeywordsButton, state.keywordCount > 0 {
                KeywordsButton(count: state.keywordCount) { onIntent(.showKeywords) }
            }
        }
        .padding(theme.spacing.gutter)
    }
}

/// 순번 탭입니다. 시스템 세그먼트 컨트롤이고 결과가 없으면 잠긴 세 칸을 둡니다. 헤더 아래 고정 줄에 둡니다.
private struct StorylineTabs: View {
    @Environment(\.manyakTheme) private var theme
    let state: StorylineState
    let onSelect: (Int) -> Void

    var body: some View {
        ManyakSegmentedControl(
            (0..<state.tabCount).map { ManyakSegment(tabLabel($0)) },
            selectedIndex: state.activeIndex,
            horizontalInset: theme.spacing.gutter,
            onSelect: onSelect
        )
        .disabled(state.storylines.isEmpty)
        .padding(.vertical, theme.spacing.compact)
    }

    /// 서버가 기대보다 많이 주면 문구가 없는 탭은 순번으로 둡니다.
    private func tabLabel(_ index: Int) -> String {
        index < StorylineState.expectedStorylineCount
            ? CreateText.text(key: "create_storyline_tab_labels_\(index)") : (index + 1).formatted()
    }
}

/// 선택한 키워드 보기 시트를 여는 유리 캡슐 버튼입니다. 고른 키워드 수를 함께 보입니다. 추가 정보의 완성 비용 상자와 같은
/// 높이와 모양입니다.
private struct KeywordsButton: View {
    @Environment(\.manyakTheme) private var theme
    let count: Int
    let action: () -> Void

    var body: some View {
        FunnelBarCapsule(action: action) {
            Text(CreateText.format("create_storyline_view_keywords_count", count))
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
        }
    }
}

/// 좋아요와 별로예요 토글입니다. 지름 40pt의 시스템 채운 원형 버튼이고 꺼지면 중립 바탕, 켜지면 좋아요는 글자색, 별로예요는 위험색 채움입니다.
///
/// 켜고 끌 때 버튼 스타일을 바꾸지 않고 채움 색만 바꿔, 같은 버튼으로 남아 VoiceOver 초점과 전환 애니메이션이 유지됩니다.
private struct RatingButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let rating: StorylineRating
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(rating == .good ? ManyakIcon.thumbUp : ManyakIcon.thumbDown)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                .foregroundStyle(iconColor)
        }
        .buttonStyle(.borderedProminent)
        .tint(fillColor)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        // 시스템 원은 아이콘에 크기별 여백을 더해 large에서 46pt이고 어떤 크기에서도 40pt가 나오지 않습니다.
        // 넘치는 원을 지름 칸 가운데에서 원으로 잘라 시스템 채움과 누름 모양을 그대로 둡니다.
        .frame(width: diameter, height: diameter)
        .clipShape(.circle)
        .manyakMinimumTouchTarget()
        .accessibilityLabel(
            CreateText.text(key: rating == .good ? "create_storyline_rating_good" : "create_storyline_rating_bad")
        )
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    /// 40pt이고, 접근성 글자 크기에서 아이콘이 커져 안쪽 여백이 compact보다 좁아지면 아이콘을 따라 커집니다.
    /// 시스템 원은 언제나 이보다 커서 잘라 낸 원이 비지 않습니다.
    private var diameter: CGFloat {
        let icon = theme.typography.bodyMedium.scaled(theme.sizes.iconSmall, for: dynamicTypeSize)
        return max(theme.sizes.input, icon + theme.spacing.compact * 2)
    }

    private var fillColor: Color {
        guard isActive else { return theme.colors.backgroundNeutral }
        return rating == .good ? theme.colors.text : theme.colors.backgroundDangerBold
    }

    /// 채운 원 위에서는 시스템 흰색 대신 채움과 대비되는 색을 줍니다. 다크의 글자색 채움은 밝습니다.
    private var iconColor: Color {
        guard isActive else { return theme.colors.text }
        return rating == .good ? theme.colors.surface : theme.colors.textInverse
    }
}

/// 생성에 쓴 키워드를 묶음별 칩으로 보이는 시트입니다. 칩은 누를 수 없습니다.
private struct SelectedKeywordsSheet: View {
    @Environment(\.manyakTheme) private var theme
    let sheet: StorylineState.KeywordsSheet
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            Text(CreateText.text("create_selected_keywords_description"))
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
            switch sheet {
            case .loading:
                ManyakProgressView()
                    .frame(maxWidth: .infinity)
            case .failed:
                ManyakLoadFailedView(message: CreateText.text("create_tags_load_failed"), onRetry: onRetry)
                    .frame(maxWidth: .infinity)
            case .loaded(let groups):
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        KeywordSectionLabel(text: label(group.kind))
                        ManyakFlowLayout(
                            horizontalSpacing: theme.spacing.compact,
                            verticalSpacing: theme.spacing.compact
                        ) {
                            ForEach(Array(group.names.enumerated()), id: \.offset) { _, name in
                                SelectedKeywordChip(name: name)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .manyakSheetContent(title: CreateText.text("create_selected_keywords_title"), onClose: onClose)
    }

    private func label(_ kind: StorylineKeywordGroup.Kind) -> String {
        switch kind {
        case .genre: CreateText.text("create_tab_genre")
        case .protagonist: CreateText.text("create_tab_protagonist")
        case .supporting(nil): CreateText.text("create_tab_supporting_character")
        case .supporting(let number?): CreateText.format("create_supporting_character_label", number)
        }
    }
}

/// 고른 키워드 하나입니다. 고른 키워드 칩과 같은 색이고 누를 수 없습니다.
private struct SelectedKeywordChip: View {
    @Environment(\.manyakTheme) private var theme
    let name: String

    var body: some View {
        Text(name)
            .manyakTextStyle(theme.typography.bodyMedium)
            .lineLimit(1)
            .manyakChip(isSelected: true)
    }
}
