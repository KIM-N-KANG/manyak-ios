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
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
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
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(minWidth: theme.sizes.minimumTouchTarget, minHeight: theme.sizes.input)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                CreateText.text(state.genreMenuOpen ? "create_genre_close_list" : "create_genre_open_list")
            )
        }
        .padding(.leading, theme.spacing.controlHorizontal)
        .keywordInputSurface()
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
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
            // 접근성 글자 크기에서는 이름 칸이 좁아지지 않게 성별을 아래 줄에 둡니다.
            let row =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
                : AnyLayout(HStackLayout(alignment: .top, spacing: theme.spacing.compact))
            row {
                KeywordNameField(
                    name: character.name,
                    placeholder: namePlaceholder,
                    isDuplicate: isDuplicate,
                    focusedField: focusedField,
                    field: .name(target)
                ) { onIntent(.changeName(target, $0)) }
                .layoutPriority(3)
                Menu {
                    Picker(
                        CreateText.text("general_gender"),
                        selection: Binding(get: { character.gender }, set: { onIntent(.changeGender(target, $0)) })
                    ) {
                        ForEach([nil] + CharacterGender.allCases.map(Optional.some), id: \.self) { gender in
                            Text(KeywordText.gender(gender)).tag(gender)
                        }
                    }
                } label: {
                    HStack {
                        Text(KeywordText.gender(character.gender))
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(character.gender == nil ? theme.colors.textSubtle : theme.colors.text)
                            .lineLimit(1)
                            // 이름 칸이 먼저 폭을 가져가도 고른 값은 잘리지 않게 글자 폭을 지킵니다.
                            .fixedSize()
                        Spacer(minLength: theme.spacing.inline)
                        Image(ManyakIcon.chevronDown)
                            .resizable()
                            .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                    .padding(.horizontal, theme.spacing.controlHorizontal)
                    .keywordInputSurface()
                }
                // 메뉴의 체크와 글자를 앱 강조색이 아니라 본문 글자색으로 둡니다.
                .tint(theme.colors.text)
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
        .keywordInputSurface(hasError: isDuplicate)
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
                        .manyakIconFrame(theme.sizes.iconTiny, scaledLike: theme.typography.labelSmall)
                }
            }
            .foregroundStyle(theme.colors.textSubtle)
            .padding(.horizontal, theme.spacing.compact)
            .frame(minHeight: theme.sizes.controlSmall)
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(theme.shapes.control))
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
                    ManyakSkeletonBlock(shape: theme.shapes.pill)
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
        ManyakContentUnavailableView(
            CreateText.text("create_tags_load_failed"),
            description: CreateText.text("create_tags_reload_description")
        ) {
            ManyakButton(CreateText.text("create_tags_reload"), role: .neutral, action: onRetry)
        }
        .padding(.vertical, theme.spacing.section)
    }
}

/// 직접 넣는 키워드 입력 시트입니다. 위쪽 막대에 제목, 닫기, 추가하기를 둡니다. 공백뿐이면 오류를 보이고 15자까지 받습니다.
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
            .keywordInputSurface(hasError: showsEmptyError)
            if showsEmptyError {
                Text(CreateText.text("create_add_keyword_error_empty"))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textDanger)
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm, action: submit)
                    .accessibilityLabel(CreateText.text("create_dialog_add"))
                    .tint(theme.colors.text)
            }
        }
        .manyakSheetContent(
            title: CreateText.format("create_add_keyword_dialog_title", KeywordText.tabLabel(category))
        ) { dismiss() }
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

extension View {
    /// 폼 입력창(`ManyakFormTextField`)과 같은 캡슐 표면입니다. 경계는 평소와 포커스 때 같은 옅은 선이고
    /// 오류일 때만 위험색입니다.
    fileprivate func keywordInputSurface(hasError: Bool = false) -> some View {
        modifier(KeywordInputSurface(hasError: hasError))
    }
}

private struct KeywordInputSurface: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    let hasError: Bool

    func body(content: Content) -> some View {
        content
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.backgroundInput, in: theme.shapes.pill)
            .overlay {
                theme.shapes.pill.strokeBorder(
                    hasError ? theme.colors.borderDanger : theme.colors.borderInputSubtle,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
            .contentShape(theme.shapes.pill)
    }
}
