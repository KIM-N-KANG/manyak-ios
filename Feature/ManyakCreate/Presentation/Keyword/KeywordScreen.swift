import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 간편 제작의 키워드 단계입니다. 장르, 주인공(나), 주변 인물 세 탭에서 키워드를 고르고 스토리라인 생성을 요청합니다.
///
/// 헤더는 뒤로 버튼 없이 닫기를 둡니다. 키보드가 열린 동안 하단 버튼을 숨깁니다.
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
        .safeAreaInset(edge: .bottom) {
            if focusedField == nil, state.draftLoad == .ready { footer(state) }
        }
        .funnelHeader(
            title: CreateText.text("create_title"),
            draftSave: FunnelDraftSave(status: state.draftSave.status, isEnabled: state.canSaveDraft) {
                store.send(.saveDraft)
            }
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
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
            GenreSection(state: state, focusedField: $focusedField) { store.send($0) }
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

/// 장르, 주인공, 주변 인물 밑줄 탭입니다. 앞 탭을 마치지 않으면 잠기고 필수 탭에는 `*`를 붙입니다.
private struct KeywordCategoryTabs: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let state: KeywordState
    let onSelect: (StoryTagCategory) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(StoryTagCategory.allCases, id: \.self) { category in
                let isSelected = category == state.activeCategory
                let isUnlocked = state.isUnlocked(category)
                Button {
                    onSelect(category)
                } label: {
                    (Text(KeywordText.tabLabel(category))
                        + Text(category.isRequired ? " *" : "")
                        .foregroundStyle(isUnlocked ? theme.colors.textDanger : theme.colors.textDisabled))
                        .manyakTextStyle(theme.typography.labelLarge)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(
                            !isUnlocked
                                ? theme.colors.textDisabled : isSelected ? theme.colors.text : theme.colors.textSubtle
                        )
                        .padding(.vertical, theme.spacing.compact)
                        .frame(maxWidth: .infinity, minHeight: theme.sizes.minimumTouchTarget)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle().fill(theme.colors.text).frame(height: theme.sizes.underlineTabIndicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isUnlocked)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(theme.colors.surface)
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
