import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 간편 제작의 키워드 단계입니다. 장르, 주인공(나), 주변 인물 세 탭에서 키워드를 고르고 스토리라인 생성을 요청합니다.
///
/// 헤더는 왼쪽에 닫기 버튼과 제목, 오른쪽에 임시 저장을 두고 그 아래에 단계 표시와 탭을 고정합니다. 하단 버튼은 시스템 하단 막대에
/// 두고 키보드가 열린 동안 숨깁니다.
public struct KeywordScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: KeywordStore
    @State private var addKeywordTarget: KeywordTarget?
    @FocusState private var focusedField: KeywordField?
    private let onOpenStoryline: (String) -> Void
    private let onClose: () -> Void

    public init(store: KeywordStore, onOpenStoryline: @escaping (String) -> Void, onClose: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onOpenStoryline = onOpenStoryline
        self.onClose = onClose
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            switch state.draftLoad {
            case .loading:
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ManyakLoadFailedView(message: CreateText.text("create_draft_load_failed")) {
                    store.send(.retryLoad)
                }
            case .ready:
                ManyakFormScrollView {
                    content(state)
                } bar: {
                    footer(state)
                }
                .manyakTopBar {
                    FunnelStepIndicator(current: 0, stepName: CreateText.text("create_step_keyword"))
                    KeywordCategoryTabs(state: state) { store.send(.selectCategory($0)) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
        .funnelNavigationBar(
            title: CreateText.text("create_title"),
            draftSave: FunnelDraftSave(status: state.draftSave.status, isEnabled: state.canSaveDraft) {
                store.send(.saveDraft)
            }
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
        .createExitConfirmation(
            warning: state.exitWarning,
            prompt: state.exitPrompt,
            onDismiss: { store.send(.dismissClose) },
            onLeave: { store.send(.confirmClose) }
        )
        .onEnterBackground { store.send(.enteredBackground) }
        .sheet(item: $addKeywordTarget) { target in
            AddKeywordSheet(category: target == .protagonist ? .protagonist : .supportingCharacter) { name in
                store.send(.addCustom(target, name: name))
            }
        }
        .manyakConfirmationAlert(
            CreateText.text("create_remove_input_title"),
            isPresented: Binding(
                get: { store.state.pendingRemoval != nil },
                set: { if !$0 { store.send(.dismissRemoval) } }
            ),
            message: CreateText.text("create_remove_input_description"),
            confirmLabel: CreateText.text("create_remove_input_confirm"),
            isDestructive: true
        ) {
            if let id = store.state.pendingRemoval { store.send(.confirmRemoval(id: id)) }
        }
        .createTutorial(store.tutorial, stage: .keyword, screen: addKeywordTarget == nil ? state.tutorialScreen : nil)
        .onAppear { store.send(.appeared) }
        #if DEBUG
            // 누르기 도구 없이 직접 넣는 키워드 시트를 캡처하도록 실행 인자 `-debugAddKeyword YES`로 엽니다.
            .task {
                guard UserDefaults.standard.bool(forKey: "debugAddKeyword") else { return }
                try? await Task.sleep(for: .seconds(2))
                openAddKeyword(.protagonist)
            }
            // 키보드가 칸을 가리지 않는지 녹화하도록 `-debugFocusLastName <초>`면 그 뒤 마지막 주변 인물 이름 칸에 초점을 둡니다.
            .task {
                let delay = UserDefaults.standard.integer(forKey: "debugFocusLastName")
                guard delay > 0 else { return }
                try? await Task.sleep(for: .seconds(delay))
                if let last = store.state.supporting.last { focusedField = .name(.supporting(id: last.id)) }
            }
        #endif
        .task {
            for await effect in store.effects() {
                switch effect {
                case .openStoryline(let draftId): onOpenStoryline(draftId)
                case .draftNotice(let notice): toast?.show(notice.text)
                case .draftNotFound: toast?.show(CreateText.text("general_editor_draft_not_found"))
                case .close: onClose()
                }
            }
        }
    }

    private func content(_ state: KeywordState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            categoryContent(state)
                .padding(.bottom, theme.spacing.gutter)
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(CreateText.text("create_keyword_title"))
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
            Text(CreateText.text("create_keyword_description"))
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
        }
        .padding(theme.spacing.gutter)
    }

    @ViewBuilder
    private func categoryContent(_ state: KeywordState) -> some View {
        switch state.activeCategory {
        case .genre:
            GenreSection(
                state: state,
                focusedField: $focusedField,
                searchField: .genreSearch,
                actions: GenreSearchActions(
                    toggle: { store.send(.toggleGenre($0)) },
                    search: { store.send(.searchGenres($0)) },
                    setMenu: { store.send(.setGenreMenu(isOpen: $0)) },
                    retry: { store.send(.retryGenres) }
                )
            ) {
                KeywordSectionLabel(text: CreateText.text("create_section_genre"), isRequired: true)
            }
            .padding([.horizontal, .top], theme.spacing.gutter)
        case .protagonist:
            KeywordCharacterForm(
                target: .protagonist,
                character: state.protagonist,
                namePlaceholder: CreateText.text("create_name_placeholder_protagonist"),
                featureRequired: true,
                state: state,
                focusedField: $focusedField,
                onIntent: { store.send($0) },
                onAddKeyword: { openAddKeyword(.protagonist) }
            )
            .padding([.horizontal, .top], theme.spacing.gutter)
        case .supportingCharacter:
            SupportingCharacterList(
                state: state,
                focusedField: $focusedField,
                onIntent: { store.send($0) },
                onAddKeyword: { openAddKeyword($0) }
            )
        }
    }

    /// 시트가 닫히면 시스템이 열기 전 초점을 되살려 이름 칸에 커서가 돌아가므로, 열기 전에 초점을 비웁니다.
    private func openAddKeyword(_ target: KeywordTarget) {
        focusedField = nil
        addKeywordTarget = target
    }

    private func footer(_ state: KeywordState) -> some View {
        let isLast = state.activeCategory.next == nil
        let error: String? =
            switch state.footerError {
            case .selectKeyword: CreateText.text("create_error_select_keyword")
            case .duplicateName: CreateText.text("create_error_duplicate_name_footer")
            case .contentRejected:
                DomainError.server(status: 422, code: "CONTENT_REJECTED", requestId: nil).userMessage
            case nil: nil
            }
        return FunnelFooter(
            error: error,
            secondary: state.activeCategory.previous == nil
                ? nil : FunnelAction(label: CreateText.text("create_cta_previous")) { store.send(.previous) },
            primary: isLast
                ? FunnelAction(label: CreateText.text("create_cta_generate_storylines"), isLoading: state.isGenerating)
                {
                    store.send(.generate)
                }
                : FunnelAction(label: CreateText.text("create_cta_next")) { store.send(.next) },
            isEnabled: state.isFooterEnabled
        )
    }
}

/// 입력 칸 초점입니다. 칩을 고르거나 검색을 마치면 키보드를 내리는 데 씁니다.
enum KeywordField: Hashable {
    case genreSearch
    case name(KeywordTarget)
}

extension KeywordTarget: Identifiable {
    public var id: String {
        switch self {
        case .protagonist: "protagonist"
        case .supporting(let id): "supporting-\(id)"
        }
    }
}

/// 장르, 주인공, 주변 인물 탭입니다. 시스템 세그먼트 컨트롤이고 필수 탭은 이름 뒤에 위험색 별표를 붙입니다.
/// 앞 탭을 마치지 않은 칸은 시스템 비활성 모양으로 잠급니다. 헤더 아래 고정 줄에 두어 내용이 그 뒤로 지나갑니다.
private struct KeywordCategoryTabs: View {
    @Environment(\.manyakTheme) private var theme
    let state: KeywordState
    let onSelect: (StoryTagCategory) -> Void

    var body: some View {
        let categories = StoryTagCategory.allCases
        ManyakSegmentedControl(
            categories.map {
                ManyakSegment(
                    KeywordText.tabLabel($0),
                    isEnabled: state.isUnlocked($0),
                    isRequired: $0.isRequired
                )
            },
            selectedIndex: categories.firstIndex(of: state.activeCategory) ?? 0,
            horizontalInset: theme.spacing.gutter
        ) { onSelect(categories[$0]) }
        .padding(.vertical, theme.spacing.compact)
    }
}

enum KeywordText {
    static func tabLabel(_ category: StoryTagCategory) -> String {
        switch category {
        case .genre: CreateText.text("create_tab_genre")
        case .protagonist: CreateText.text("create_tab_protagonist")
        case .supportingCharacter: CreateText.text("create_tab_supporting_character")
        }
    }

    static func addKeywordPlaceholder(_ category: StoryTagCategory) -> String {
        switch category {
        case .genre: CreateText.text("create_add_keyword_placeholder_genre")
        case .protagonist: CreateText.text("create_add_keyword_placeholder_protagonist")
        case .supportingCharacter: CreateText.text("create_add_keyword_placeholder_supporting_character")
        }
    }

    static func gender(_ gender: CharacterGender?) -> String {
        switch gender {
        case nil: CreateText.text("create_gender_random")
        case .male: CreateText.text("create_gender_male")
        case .female: CreateText.text("create_gender_female")
        }
    }
}
