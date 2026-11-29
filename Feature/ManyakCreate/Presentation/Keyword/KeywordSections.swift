import ManyakDesignSystem
import SwiftUI

/// 장르 탭입니다. 검색 입력 아래 메뉴로 전체 장르를 찾고, 대표 장르와 고른 장르는 칩으로 둡니다.
struct GenreSection: View {
    @Environment(\.manyakTheme) private var theme
    let state: KeywordState
    var focusedField: FocusState<KeywordField?>.Binding
    let onIntent: (KeywordIntent) -> Void
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("create_section_genre"), isRequired: true)
            searchField
            if state.genreMenuOpen { menu }
            if state.needsGenreReselection {
                GenreMenuMessage(text: CreateText.text("create_genre_legacy_notice"))
            }
            if state.catalog != nil {
                ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.compact) {
                    ForEach(state.genreChips) { genre in
                        let selected = state.genres.contains(genre.id)
                        KeywordChip(label: genre.name, isSelected: selected, isEnabled: selected || !state.isAtGenreCap)
                        {
                            onIntent(.toggleGenre(genre.id))
                        }
                    }
                }
            } else if state.catalogFailed {
                KeywordLoadFailure { onIntent(.retryGenres) }
            } else {
                KeywordChipSkeleton()
            }
        }
        .onChange(of: state.genreQuery) { _, new in
            if new.isEmpty { query = "" }
        }
        .onAppear { query = state.genreQuery }
    }

    private var searchField: some View {
        HStack(spacing: theme.spacing.compact) {
            Image(ManyakIcon.search)
                .resizable()
                .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                .foregroundStyle(theme.colors.textSubtle)
                .accessibilityHidden(true)
            TextField(CreateText.text("create_genre_search_placeholder"), text: $query)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .focused(focusedField, equals: .genreSearch)
                .submitLabel(.done)
                .onSubmit { closeMenu() }
                .onChange(of: query) { _, new in
                    if new.count > KeywordState.genreQueryMax {
                        query = String(new.prefix(KeywordState.genreQueryMax))
                        return
                    }
                    // Store가 비운 검색어를 칸에 옮긴 변화는 다시 검색하지 않습니다.
                    if new != state.genreQuery { onIntent(.searchGenres(new)) }
                }
            Button {
                if state.genreMenuOpen { closeMenu() } else { onIntent(.setGenreMenu(isOpen: true)) }
            } label: {
                Image(ManyakIcon.chevronExpandY)
                    .resizable()
                    .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(width: theme.sizes.minimumTouchTarget, height: theme.sizes.input)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                CreateText.text(state.genreMenuOpen ? "create_genre_close_list" : "create_genre_open_list")
            )
        }
        .padding(.leading, theme.spacing.controlHorizontal)
        .frame(minHeight: theme.sizes.input)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(
                focusedField.wrappedValue == .genreSearch ? theme.colors.borderFocused : theme.colors.borderInput,
                lineWidth: theme.sizes.inputBorderWidth
            )
        }
    }

    private var menu: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.spacing.inline) {
                if state.genreShowsLoading {
                    GenreMenuMessage(text: CreateText.text("create_genre_search_loading"))
                } else if !state.genreSearching, state.genreSearchFailed || state.catalogFailed {
                    Button {
                        onIntent(.retryGenres)
                    } label: {
                        GenreMenuMessage(text: CreateText.text("create_genre_search_retry"))
                    }
                    .buttonStyle(.plain)
                } else if state.genreResults.isEmpty {
                    if state.genreSearching {
                        Color.clear.frame(height: theme.sizes.input)
                    } else {
                        GenreMenuMessage(text: CreateText.text("create_genre_search_empty"))
                    }
                } else {
                    ForEach(state.genreResults) { genre in
                        let selected = state.genres.contains(genre.id)
                        GenreMenuRow(
                            name: genre.name,
                            isSelected: selected,
                            isEnabled: state.catalog != nil && (selected || !state.isAtGenreCap)
                        ) {
                            onIntent(.toggleGenre(genre.id))
                            focusedField.wrappedValue = nil
                        }
                    }
                }
            }
            .padding(theme.spacing.inline)
        }
        .frame(maxHeight: theme.sizes.menuMaxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(theme.colors.border, lineWidth: theme.sizes.inputBorderWidth)
        }
    }

    private func closeMenu() {
        onIntent(.setGenreMenu(isOpen: false))
        focusedField.wrappedValue = nil
    }
}

private struct GenreMenuRow: View {
    @Environment(\.manyakTheme) private var theme
    let name: String
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.compact) {
                Text(name)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(ManyakIcon.check)
                        .resizable()
                        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                        .foregroundStyle(theme.colors.textSubtle)
                }
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .frame(minHeight: theme.sizes.input)
            .background(
                isSelected ? theme.colors.backgroundNeutral : theme.colors.surfaceRaised,
                in: theme.shapes.menuItem
            )
            .contentShape(theme.shapes.menuItem)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct GenreMenuMessage: View {
    @Environment(\.manyakTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .manyakTextStyle(theme.typography.bodySmall)
            .foregroundStyle(theme.colors.textSubtle)
            .padding(theme.spacing.controlHorizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 인물 하나의 입력입니다. 기본 정보(이름, 성별)와 특징 키워드를 받습니다.
struct KeywordCharacterForm: View {
    @Environment(\.manyakTheme) private var theme
    let target: KeywordTarget
    let character: KeywordCharacter
    let namePlaceholder: String
    let featureRequired: Bool
    let state: KeywordState
    var focusedField: FocusState<KeywordField?>.Binding
    let onIntent: (KeywordIntent) -> Void
    let onAddKeyword: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("create_section_basic_info"))
            HStack(alignment: .top, spacing: theme.spacing.compact) {
                KeywordNameField(
                    name: character.name,
                    placeholder: namePlaceholder,
                    isDuplicate: isDuplicate,
                    focusedField: focusedField,
                    field: .name(target)
                ) { onIntent(.changeName(target, $0)) }
                .layoutPriority(3)
                Menu {
                    ForEach([nil] + CharacterGender.allCases.map(Optional.some), id: \.self) { gender in
                        Button(KeywordText.gender(gender)) { onIntent(.changeGender(target, gender)) }
                    }
                } label: {
                    HStack {
                        Text(KeywordText.gender(character.gender))
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(character.gender == nil ? theme.colors.textSubtlest : theme.colors.text)
                            .lineLimit(1)
                        Spacer(minLength: theme.spacing.inline)
                        Image(ManyakIcon.chevronDown)
                            .resizable()
                            .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                    .padding(.horizontal, theme.spacing.controlHorizontal)
                    .frame(minHeight: theme.sizes.input)
                    .background(theme.colors.surfaceRaised, in: theme.shapes.control)
                    .overlay {
                        theme.shapes.control.strokeBorder(
                            theme.colors.borderInput,
                            lineWidth: theme.sizes.inputBorderWidth
                        )
                    }
                }
                .layoutPriority(2)
            }
            if isDuplicate {
                Text(CreateText.text("create_error_duplicate_name"))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textDanger)
            }
            Text(CreateText.text("create_character_random_hint"))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            KeywordSectionLabel(text: CreateText.text("create_section_feature"), isRequired: featureRequired)
                .padding(.top, theme.spacing.gutter)
            featureChips
            if !featureRequired {
                Text(CreateText.text("create_feature_random_hint"))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
    }

    private var isDuplicate: Bool {
        let id: Int =
            switch target {
            case .protagonist: 0
            case .supporting(let id): id
            }
        return state.duplicateNameIds.contains(id)
    }

    @ViewBuilder
    private var featureChips: some View {
        let category: StoryTagCategory = target == .protagonist ? .protagonist : .supportingCharacter
        let atCap = state.isAtSelectionCap(target)
        switch state.tags {
        case .loading:
            KeywordChipSkeleton()
        case .failed:
            KeywordLoadFailure { onIntent(.retryTags) }
        case .loaded:
            ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.compact) {
                ForEach(state.tags(for: category)) { tag in
                    let selected = character.selectedTagIds.contains(tag.id)
                    KeywordChip(label: tag.name, isSelected: selected, isEnabled: selected || !atCap) {
                        onIntent(.toggleTag(target, tag.id))
                    }
                }
                ForEach(Array(character.customTags.enumerated()), id: \.offset) { index, custom in
                    KeywordChip(label: custom.name, isSelected: custom.selected, isEnabled: custom.selected || !atCap) {
                        onIntent(.toggleCustom(target, index: index))
                    }
                }
                KeywordAddButton(label: CreateText.text("create_add_keyword"), isEnabled: !atCap, action: onAddKeyword)
            }
        }
    }
}

/// 이름 입력입니다. 한글 조합 중 글자를 되돌리지 않도록 화면이 글자를 가지고 Store에는 바뀐 값만 보냅니다.
private struct KeywordNameField: View {
    @Environment(\.manyakTheme) private var theme
    let name: String
    let placeholder: String
    let isDuplicate: Bool
    var focusedField: FocusState<KeywordField?>.Binding
    let field: KeywordField
    let onChange: (String) -> Void
    @State private var text = ""
    @State private var didLoad = false

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            TextField(placeholder, text: $text)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .focused(focusedField, equals: field)
                .submitLabel(.done)
                .onChange(of: text) { _, new in
                    if new.count > KeywordState.nameMax { text = String(new.prefix(KeywordState.nameMax)) }
                    onChange(text)
                }
            Text("\(text.count)/\(KeywordState.nameMax)")
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtlest)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, theme.spacing.controlHorizontal)
        .frame(minHeight: theme.sizes.input)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(
                isDuplicate
                    ? theme.colors.borderDanger
                    : focusedField.wrappedValue == field ? theme.colors.borderFocused : theme.colors.borderInput,
                lineWidth: theme.sizes.inputBorderWidth
            )
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            text = name
        }
    }
}

/// 주변 인물 탭입니다. 인물마다 접고 지울 수 있는 묶음을 두고 마지막에 인물 추가 버튼을 둡니다.
struct SupportingCharacterList: View {
    @Environment(\.manyakTheme) private var theme
    let state: KeywordState
    var focusedField: FocusState<KeywordField?>.Binding
    let onIntent: (KeywordIntent) -> Void
    let onAddKeyword: (KeywordTarget) -> Void

    private static let placeholderCount = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(state.supporting.enumerated()), id: \.element.id) { index, item in
                section(index: index, item: item)
                    .id(item.id)
            }
            if state.supporting.isEmpty {
                Text(CreateText.text("create_supporting_empty_description"))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtlest)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, theme.spacing.gutter)
            }
            KeywordAddButton(
                label: CreateText.text("create_add_character"),
                isEnabled: state.supporting.count < KeywordState.supportingMax
            ) { onIntent(.addSupporting) }
            .frame(maxWidth: .infinity)
            .padding(.top, theme.spacing.gutter)
        }
        .padding(.horizontal, theme.spacing.gutter)
    }

    private func section(index: Int, item: KeywordState.Supporting) -> some View {
        let isExpanded = !state.collapsed.contains(item.id)
        let order = index + 1
        let label =
            item.character.name.trimmingCharacters(in: .whitespaces).isEmpty
            ? CreateText.format("create_supporting_character_label", order) : item.character.name
        return VStack(alignment: .leading, spacing: theme.spacing.compact) {
            HStack(spacing: theme.spacing.compact) {
                Text(label)
                    .manyakTextStyle(theme.typography.titleMediumStrong)
                    .foregroundStyle(theme.colors.text)
                    .lineLimit(1)
                Text(CreateText.format("create_supporting_character_count", order, KeywordState.supportingMax))
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.textSubtle)
                Spacer(minLength: 0)
                SupportingHeaderButton(
                    label: CreateText.text(isExpanded ? "create_section_collapse" : "create_section_expand"),
                    icon: isExpanded ? .angleUp : .angleDown
                ) { onIntent(.toggleCollapse(id: item.id)) }
                SupportingHeaderButton(label: CreateText.text("create_supporting_delete"), icon: nil) {
                    onIntent(.removeSupporting(id: item.id))
                }
            }
            .padding(.top, theme.spacing.gutter)
            if isExpanded {
                KeywordCharacterForm(
                    target: .supporting(id: item.id),
                    character: item.character,
                    namePlaceholder: CreateText.text(
                        key: "create_name_placeholders_supporting_\(index % Self.placeholderCount)"
                    ),
                    featureRequired: false,
                    state: state,
                    focusedField: focusedField,
                    onIntent: onIntent,
                    onAddKeyword: { onAddKeyword(.supporting(id: item.id)) }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(theme.motion.expand, value: isExpanded)
    }
}

private struct SupportingHeaderButton: View {
    @Environment(\.manyakTheme) private var theme
    let label: String
    let icon: ManyakIcon?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.hairline) {
                Text(label)
                    .manyakTextStyle(theme.typography.labelSmall)
                if let icon {
                    Image(icon)
                        .resizable()
                        .frame(width: theme.sizes.iconTiny, height: theme.sizes.iconTiny)
                }
            }
            .foregroundStyle(theme.colors.textSubtle)
            .padding(.horizontal, theme.spacing.compact)
            .frame(minHeight: theme.sizes.controlSmall)
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.control))
        .frame(minHeight: theme.sizes.minimumTouchTarget)
    }
}

/// 키워드 목록을 받는 동안의 칩 골격입니다.
struct KeywordChipSkeleton: View {
    @Environment(\.manyakTheme) private var theme
    var body: some View {
        ManyakSkeleton {
            ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.compact) {
                ForEach(Array(theme.sizes.keywordSkeletonChipWidths.enumerated()), id: \.offset) { _, width in
                    ManyakSkeletonBlock(shape: theme.shapes.control)
                        .frame(width: width, height: theme.sizes.input)
                }
            }
        }
    }
}

/// 키워드나 장르를 받지 못했을 때의 안내와 다시 불러오기입니다.
struct KeywordLoadFailure: View {
    @Environment(\.manyakTheme) private var theme
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: theme.spacing.block) {
            VStack(spacing: theme.spacing.compact) {
                Text(CreateText.text("create_tags_load_failed"))
                    .manyakTextStyle(theme.typography.titleMedium)
                    .foregroundStyle(theme.colors.textDanger)
                Text(CreateText.text("create_tags_reload_description"))
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.text)
            }
            .multilineTextAlignment(.center)
            ManyakButton(CreateText.text("create_tags_reload"), role: .neutral, action: onRetry)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, theme.spacing.section)
    }
}

/// 직접 넣는 키워드 입력 시트입니다. 공백뿐이면 오류를 보이고 15자까지 받습니다.
struct AddKeywordSheet: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let category: StoryTagCategory
    let onSubmit: (String) -> Void
    @State private var text = ""
    @State private var showsEmptyError = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(CreateText.format("create_add_keyword_dialog_title", KeywordText.tabLabel(category)))
                .manyakTextStyle(theme.typography.titleMedium)
                .foregroundStyle(theme.colors.text)
            Text(CreateText.text("create_add_keyword_dialog_description"))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            Text(CreateText.text("create_add_keyword_label"))
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
                .padding(.top, theme.spacing.compact)
            HStack(spacing: theme.spacing.compact) {
                TextField(KeywordText.addKeywordPlaceholder(category), text: $text)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit(submit)
                    .onChange(of: text) { _, new in
                        if new.count > KeywordState.customKeywordMax {
                            text = String(new.prefix(KeywordState.customKeywordMax))
                        }
                        if !new.trimmingCharacters(in: .whitespaces).isEmpty { showsEmptyError = false }
                    }
                Text("\(text.count)/\(KeywordState.customKeywordMax)")
                    .manyakTextStyle(theme.typography.labelSmall)
                    .foregroundStyle(theme.colors.textSubtlest)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.surfaceRaised, in: theme.shapes.control)
            .overlay {
                theme.shapes.control.strokeBorder(
                    showsEmptyError ? theme.colors.borderDanger : theme.colors.borderInput,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
            if showsEmptyError {
                Text(CreateText.text("create_add_keyword_error_empty"))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textDanger)
            }
            HStack(spacing: theme.spacing.compact) {
                Spacer()
                ManyakTextButton(CreateText.text("create_dialog_close"), tone: .subtle) { dismiss() }
                ManyakButton(CreateText.text("create_dialog_add"), action: submit)
            }
            .padding(.top, theme.spacing.gutter)
        }
        .padding(theme.spacing.section)
        .presentationDetents([.medium])
        .manyakSheetContent()
        .onAppear { isFocused = true }
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showsEmptyError = true
            return
        }
        onSubmit(trimmed)
        dismiss()
    }
}
