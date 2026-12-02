import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 간편 제작의 키워드 단계입니다. 장르, 주인공(나), 주변 인물 세 탭에서 키워드를 고르고 스토리라인 생성을 요청합니다.
///
/// 헤더는 뒤로 버튼 없이 왼쪽 제목과 임시 저장, 닫기를 둡니다. 하단 버튼은 시스템 하단 막대에 두고 키보드가 열린 동안 숨깁니다.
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
                FunnelStepIndicator(current: 0, stepName: CreateText.text("create_step_keyword"))
                content(state)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if focusedField == nil, state.draftLoad == .ready { footer(state) }
        }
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
        .createTutorial(store.tutorial, screen: addKeywordTarget == nil ? state.tutorialScreen : nil)
        .onAppear { store.send(.appeared) }
        #if DEBUG
            // 누르기 도구 없이 직접 넣는 키워드 시트를 캡처하도록 실행 인자 `-debugAddKeyword YES`로 엽니다.
            .task {
                guard UserDefaults.standard.bool(forKey: "debugAddKeyword") else { return }
                try? await Task.sleep(for: .seconds(2))
                addKeywordTarget = .protagonist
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
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    title
                    Section {
                        categoryContent(state)
                            .padding(.bottom, theme.spacing.gutter)
                    } header: {
                        KeywordCategoryTabs(state: state) { store.send(.selectCategory($0)) }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: state.supporting.count) { old, new in
                if new > old, let last = state.supporting.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .center) }
                }
            }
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
                onAddKeyword: { addKeywordTarget = .protagonist }
            )
            .padding([.horizontal, .top], theme.spacing.gutter)
        case .supportingCharacter:
            SupportingCharacterList(
                state: state,
                focusedField: $focusedField,
                onIntent: { store.send($0) },
                onAddKeyword: { addKeywordTarget = $0 }
            )
        }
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

/// 입력 칸 초점입니다. 키보드가 열린 동안 하단 버튼을 숨기는 데 씁니다.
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

/// 장르, 주인공, 주변 인물 탭입니다. 시스템 세그먼트 컨트롤이고 필수 탭은 이름 뒤에 `*`를 붙입니다.
/// 앞 탭을 마치지 않은 칸은 시스템 비활성 모양으로 잠급니다.
private struct KeywordCategoryTabs: View {
    @Environment(\.manyakTheme) private var theme
    let state: KeywordState
    let onSelect: (StoryTagCategory) -> Void

    var body: some View {
        let categories = StoryTagCategory.allCases
        KeywordCategorySegments(
            titles: categories.map { KeywordText.tabLabel($0) + ($0.isRequired ? " *" : "") },
            enabled: categories.map(state.isUnlocked),
            selectedIndex: categories.firstIndex(of: state.activeCategory) ?? 0
        ) { onSelect(categories[$0]) }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.compact)
        .background(theme.colors.surface)
    }
}

/// 칸마다 잠글 수 있는 시스템 세그먼트 컨트롤입니다. SwiftUI `Picker(.segmented)`는 칸 하나만 비활성으로 그리지 못해
/// UIKit 컨트롤을 그대로 씁니다.
private struct KeywordCategorySegments: UIViewRepresentable {
    let titles: [String]
    let enabled: [Bool]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: titles)
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.onSelect = onSelect
        for (index, title) in titles.enumerated() {
            if control.titleForSegment(at: index) != title { control.setTitle(title, forSegmentAt: index) }
            control.setEnabled(enabled[index], forSegmentAt: index)
        }
        if control.selectedSegmentIndex != selectedIndex { control.selectedSegmentIndex = selectedIndex }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
        let fitting = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? fitting.width, height: fitting.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    @MainActor
    final class Coordinator: NSObject {
        var onSelect: (Int) -> Void

        init(onSelect: @escaping (Int) -> Void) {
            self.onSelect = onSelect
        }

        @objc func changed(_ control: UISegmentedControl) {
            onSelect(control.selectedSegmentIndex)
        }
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
