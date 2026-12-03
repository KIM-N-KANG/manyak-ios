import ManyakDesignSystem
import SwiftUI

/// 고른 탭의 입력입니다.
struct GeneralTabContent: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            switch context.state.tab {
            case .profile: profile
            case .settings: settings
            case .protagonist: protagonist
            case .supporting: GeneralSupportingSection(context: context)
            case .start: GeneralStartSection(context: context)
            case .events: GeneralEventsSection(context: context)
            case .publish: GeneralPublishSection(context: context)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var profile: some View {
        GeneralImageField(
            context: context,
            slot: .cover,
            label: CreateText.text("general_cover"),
            ratioHint: CreateText.text("general_cover_ratio_hint")
        )
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.title),
            placeholder: CreateText.text("general_title_placeholder"),
            hint: CreateText.text("general_title_hint")
        )
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.intro),
            placeholder: CreateText.text("general_intro_placeholder"),
            hint: CreateText.text("general_intro_hint"),
            minimumLines: GeneralTextLines.short
        )
    }

    @ViewBuilder private var settings: some View {
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.world),
            placeholder: CreateText.text("general_world_placeholder"),
            hint: CreateText.text("general_world_hint"),
            minimumLines: GeneralTextLines.world
        )
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.progression),
            placeholder: CreateText.text("general_progression_placeholder"),
            hint: CreateText.text("general_progression_hint"),
            minimumLines: GeneralTextLines.long
        )
        GeneralRatioField(context: context)
    }

    @ViewBuilder private var protagonist: some View {
        GeneralBasicInfo(
            context: context,
            character: context.state.form.protagonist,
            itemId: nil,
            placeholder: CreateText.text("general_protagonist_name_placeholder"),
            hint: CreateText.text("general_protagonist_basic_hint")
        )
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.protagonistFeature),
            placeholder: CreateText.text("general_protagonist_feature_placeholder"),
            hint: CreateText.text("general_protagonist_feature_hint"),
            minimumLines: GeneralTextLines.long
        )
    }
}

/// 여러 줄 입력이 비어 있어도 처음부터 확보하는 줄 수입니다. 긴 글을 받는 칸일수록 넉넉하게 둡니다.
enum GeneralTextLines {
    static let compact = 2
    static let short = 3
    static let long = 5
    static let world = 7
}

/// 접는 반복 항목 하나입니다. 머리 줄 아래 입력을 위 변을 붙잡고 여닫습니다.
///
/// 머리 줄 띠는 탭 입력의 좌우 여백 밖으로 늘려 화면 끝까지 닿게 합니다. 펼친 입력은 아래 여백을 깔고 있어
/// 접힌 머리 줄끼리만 붙습니다.
struct GeneralCollapsibleItem<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext
    let id: String
    let title: String
    let count: String
    /// 지울 수 없는 항목이면 `nil`입니다.
    let removal: GeneralItemRef?
    @ViewBuilder let content: Content

    var body: some View {
        let isExpanded = !context.state.isCollapsed(id)
        VStack(alignment: .leading, spacing: 0) {
            CollapsibleItemHeader(
                title: title,
                count: count,
                isExpanded: isExpanded,
                onToggle: { context.send(.toggleCollapse(id)) },
                onDelete: removal.map { item in { context.send(.remove(item)) } },
                isDeleteEnabled: context.isEnabled
            )
            // 탭 입력 전체에 두른 좌우 gutter(`GeneralCreateScreen`)만큼 늘립니다.
            .padding(.horizontal, -theme.spacing.gutter)
            if isExpanded {
                VStack(alignment: .leading, spacing: theme.spacing.section) {
                    content
                }
                .padding(.vertical, theme.spacing.gutter)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(theme.motion.expand, value: isExpanded)
        .id(id)
    }
}

extension GeneralFormContext {
    /// 반복 항목 아래 추가 버튼 위 간격입니다. 펼친 마지막 항목은 아래 여백을 이미 깔고 있어 간격을 두지 않습니다.
    func addButtonGap(after lastId: String?, _ gap: CGFloat) -> CGFloat {
        guard let lastId, !state.isCollapsed(lastId) else { return gap }
        return 0
    }
}

/// 반복 항목 머리 줄의 이름입니다. 비었으면 순번 이름입니다.
private func itemTitle(_ name: String, fallback key: String, order: Int) -> String {
    let trimmed = name.trimmed
    return trimmed.isEmpty ? String(format: CreateText.text(key: key), order) : trimmed
}

struct GeneralSupportingSection: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    private static let placeholderCount = 5

    var body: some View {
        let form = context.state.form
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(form.supporting.enumerated()), id: \.element.id) { index, character in
                GeneralCollapsibleItem(
                    context: context,
                    id: character.id,
                    title: itemTitle(character.name, fallback: "general_character_fallback", order: index + 1),
                    count: CreateText.format("general_item_count", index + 1, GeneralStoryForm.supportingMax),
                    removal: form.supporting.count > 1 ? .supporting(character.id) : nil
                ) {
                    fields(character, index: index)
                }
            }
            KeywordAddButton(
                label: CreateText.text("create_add_character"),
                isEnabled: context.isEnabled && form.supporting.count < GeneralStoryForm.supportingMax
            ) { context.send(.addSupporting) }
            .frame(maxWidth: .infinity)
            .padding(.top, context.addButtonGap(after: form.supporting.last?.id, theme.spacing.gutter))
            .animation(
                theme.motion.expand,
                value: context.addButtonGap(after: form.supporting.last?.id, theme.spacing.gutter)
            )
        }
    }

    @ViewBuilder
    private func fields(_ character: GeneralCharacter, index: Int) -> some View {
        GeneralImageField(
            context: context,
            slot: .character(character.id),
            label: CreateText.text("general_character_image"),
            ratioHint: CreateText.text("general_character_image_ratio_hint"),
            description: CreateText.text("general_character_image_hint")
        )
        GeneralBasicInfo(
            context: context,
            character: character,
            itemId: character.id,
            placeholder: CreateText.text(key: "general_supporting_name_placeholders_\(index % Self.placeholderCount)"),
            hint: CreateText.text("general_supporting_basic_hint")
        )
        GeneralTextInput(
            context: context,
            target: .character(.characterDescription, character.id),
            isRequired: false,
            placeholder: CreateText.text("general_character_description_placeholder"),
            hint: CreateText.text("general_character_description_hint"),
            minimumLines: GeneralTextLines.compact
        )
        GeneralTextInput(
            context: context,
            target: .character(.characterFeature, character.id),
            isRequired: false,
            placeholder: CreateText.text("general_supporting_feature_placeholder"),
            hint: CreateText.text("general_supporting_feature_hint"),
            minimumLines: GeneralTextLines.long
        )
    }
}

struct GeneralStartSection: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    var body: some View {
        if let start = context.state.selectedStart {
            VStack(alignment: .leading, spacing: theme.spacing.section) {
                GeneralStartChips(context: context)
                fields(start)
                endings(start)
            }
            .id(start.id)
        }
    }

    @ViewBuilder
    private func fields(_ start: GeneralStartSetting) -> some View {
        GeneralTextInput(
            context: context,
            target: .start(.startName, start.id),
            placeholder: CreateText.text("general_start_name_placeholder"),
            hint: CreateText.text("general_start_name_hint")
        )
        GeneralTextInput(
            context: context,
            target: .start(.prologue, start.id),
            placeholder: CreateText.text("general_prologue_placeholder"),
            hint: CreateText.text("general_prologue_hint"),
            minimumLines: GeneralTextLines.long
        )
        GeneralTextInput(
            context: context,
            target: .start(.situation, start.id),
            placeholder: CreateText.text("general_situation_placeholder"),
            hint: CreateText.text("general_situation_hint"),
            minimumLines: GeneralTextLines.long
        )
        suggestedInputs(start)
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("general_ending"))
            GeneralFieldHint(error: nil, hint: CreateText.text("general_ending_hint"))
        }
    }

    /// 추천 입력 세 칸은 이름표와 안내를 한 번만 두고 오류도 한 자리에 보입니다.
    private func suggestedInputs(_ start: GeneralStartSetting) -> some View {
        let targets = (0..<GeneralStoryForm.suggestedInputCount).map {
            GeneralFieldTarget.start(.suggestedInput($0), start.id)
        }
        return VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("general_suggested_input"), isRequired: true)
            ForEach(Array(targets.enumerated()), id: \.offset) { index, target in
                GeneralTextInput(
                    context: context,
                    target: target,
                    label: CreateText.format("general_suggested_number", index + 1),
                    placeholder: CreateText.text(key: "general_suggested_input_placeholders_\(index)"),
                    minimumLines: GeneralTextLines.compact,
                    showsFrame: false
                )
            }
            GeneralFieldHint(
                error: targets.lazy.compactMap(context.message).first,
                hint: CreateText.text("general_suggested_input_hint")
            )
        }
    }

    private func endings(_ start: GeneralStartSetting) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(start.endings.enumerated()), id: \.element.id) { index, ending in
                GeneralCollapsibleItem(
                    context: context,
                    id: ending.id,
                    title: itemTitle(ending.name, fallback: "general_ending_fallback", order: index + 1),
                    count: CreateText.format("general_item_count", index + 1, GeneralStoryForm.endingMax),
                    removal: .ending(ending.id, startId: start.id)
                ) {
                    endingFields(ending, startId: start.id)
                }
            }
            KeywordAddButton(
                label: CreateText.text("general_add_ending"),
                isEnabled: context.isEnabled && start.endings.count < GeneralStoryForm.endingMax
            ) { context.send(.addEnding(startId: start.id)) }
            .frame(maxWidth: .infinity)
            .padding(.top, context.addButtonGap(after: start.endings.last?.id, theme.spacing.gutter))
            .animation(
                theme.motion.expand,
                value: context.addButtonGap(after: start.endings.last?.id, theme.spacing.gutter)
            )
        }
    }

    @ViewBuilder
    private func endingFields(_ ending: GeneralEnding, startId: String) -> some View {
        GeneralTextInput(
            context: context,
            target: .ending(.endingName, ending.id, startId: startId),
            placeholder: CreateText.text("general_ending_name_placeholder"),
            hint: CreateText.text("general_ending_name_hint")
        )
        GeneralTextInput(
            context: context,
            target: .ending(.minTurns, ending.id, startId: startId),
            placeholder: CreateText.text("general_min_turns_placeholder"),
            hint: CreateText.text("general_min_turns_hint")
        )
        GeneralTextInput(
            context: context,
            target: .ending(.condition, ending.id, startId: startId),
            placeholder: CreateText.text("general_condition_placeholder"),
            hint: CreateText.text("general_condition_hint"),
            minimumLines: GeneralTextLines.short
        )
        GeneralTextInput(
            context: context,
            target: .ending(.epilogue, ending.id, startId: startId),
            placeholder: CreateText.text("general_epilogue_placeholder"),
            hint: CreateText.text("general_epilogue_hint"),
            minimumLines: GeneralTextLines.short
        )
    }
}

/// 시작 상황 칩 줄입니다. 첫 칩 밖에는 지우기를 두고, 다른 시작 상황에 오류가 있으면 그 칩을 위험색으로 그립니다.
private struct GeneralStartChips: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    private static let labelMax = 8

    var body: some View {
        let state = context.state
        ScrollView(.horizontal) {
            HStack(spacing: theme.spacing.compact) {
                ForEach(Array(state.form.startSettings.enumerated()), id: \.element.id) { index, start in
                    chip(start, index: index, isSelected: start.id == state.selectedStart?.id)
                }
                KeywordAddButton(
                    label: CreateText.text("general_add"),
                    isEnabled: context.isEnabled && state.form.startSettings.count < GeneralStoryForm.startMax
                ) { context.send(.addStart) }
            }
            .padding(.vertical, theme.spacing.hairline)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func label(_ start: GeneralStartSetting, index: Int) -> String {
        let name = start.name.trimmed
        guard !name.isEmpty else { return CreateText.format("general_start_fallback", index + 1) }
        return name.count > Self.labelMax ? String(name.prefix(Self.labelMax)) + "…" : name
    }

    private func chip(_ start: GeneralStartSetting, index: Int, isSelected: Bool) -> some View {
        let text = label(start, index: index)
        let hasError = context.state.errorStarts.contains(start.id)
        let foreground = hasError && !isSelected ? theme.colors.textDanger : theme.colors.text
        let border =
            isSelected ? theme.colors.borderSelected : hasError ? theme.colors.borderDanger : theme.colors.border
        return HStack(spacing: theme.spacing.inline) {
            Button {
                context.send(.selectStart(start.id))
            } label: {
                Text(text)
                    .manyakTextStyle(isSelected ? theme.typography.labelLarge : theme.typography.bodyMedium)
                    .lineLimit(1)
                    .frame(minHeight: theme.sizes.input)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            if index > 0 {
                Button {
                    context.send(.remove(.start(start.id)))
                } label: {
                    Image(ManyakIcon.close)
                        .resizable()
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .frame(minHeight: theme.sizes.input)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!context.isEnabled)
                .accessibilityLabel(CreateText.format("general_remove_named", text))
            }
        }
        .foregroundStyle(foreground)
        .padding(.leading, theme.spacing.controlHorizontal)
        .padding(.trailing, index > 0 ? theme.spacing.compact : theme.spacing.controlHorizontal)
        .background(isSelected ? theme.colors.backgroundSelected : theme.colors.surfaceRaised, in: theme.shapes.pill)
        .overlay { theme.shapes.pill.strokeBorder(border, lineWidth: theme.sizes.borderWidth) }
    }
}

struct GeneralEventsSection: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    var body: some View {
        let events = context.state.form.mainEvents
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                KeywordSectionLabel(text: CreateText.text("general_events"))
                GeneralFieldHint(error: nil, hint: CreateText.text("general_events_hint"))
            }
            .padding(.bottom, theme.spacing.gutter)
            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                GeneralCollapsibleItem(
                    context: context,
                    id: event.id,
                    title: itemTitle(event.name, fallback: "general_event_fallback", order: index + 1),
                    count: CreateText.format("general_item_count", index + 1, GeneralStoryForm.eventMax),
                    removal: .event(event.id)
                ) {
                    fields(event)
                }
            }
            KeywordAddButton(
                label: CreateText.text("general_add_event"),
                isEnabled: context.isEnabled && events.count < GeneralStoryForm.eventMax
            ) { context.send(.addEvent) }
            .frame(maxWidth: .infinity)
            .padding(.top, context.addButtonGap(after: events.last?.id, theme.spacing.gutter))
            .animation(theme.motion.expand, value: context.addButtonGap(after: events.last?.id, theme.spacing.gutter))
        }
    }

    @ViewBuilder
    private func fields(_ event: GeneralMainEvent) -> some View {
        GeneralTextInput(
            context: context,
            target: .event(.eventName, event.id),
            placeholder: CreateText.text("general_event_name_placeholder"),
            hint: CreateText.text("general_event_name_hint")
        )
        GeneralTextInput(
            context: context,
            target: .event(.eventDescription, event.id),
            placeholder: CreateText.text("general_event_description_placeholder"),
            hint: CreateText.text("general_event_description_hint"),
            minimumLines: GeneralTextLines.long
        )
        GeneralTextInput(
            context: context,
            target: .event(.keySentence, event.id),
            placeholder: CreateText.text("general_key_sentence_placeholder"),
            hint: CreateText.text("general_key_sentence_hint"),
            minimumLines: GeneralTextLines.short
        )
    }
}

struct GeneralPublishSection: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    var body: some View {
        let state = context.state
        let genres = GeneralFieldTarget(.genres)
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            GenreSection(
                state: state,
                focusedField: context.focus,
                searchField: AnyHashable(GeneralSearchField.genre),
                actions: GenreSearchActions(
                    toggle: { context.send(.toggleGenre($0)) },
                    search: { context.send(.searchGenres($0)) },
                    setMenu: { context.send(.setGenreMenu(isOpen: $0)) },
                    retry: { context.send(.retryGenres) }
                )
            ) {
                genreLabel
            }
            .disabled(!context.isEnabled)
            GeneralFieldHint(error: context.message(genres), hint: CreateText.text("general_genres_hint"))
        }
        .id(genres)
        GeneralTextInput(
            context: context,
            target: GeneralFieldTarget(.description),
            isRequired: false,
            placeholder: CreateText.text("general_description_placeholder"),
            hint: CreateText.text("general_description_hint"),
            minimumLines: GeneralTextLines.long
        )
        Toggle(isOn: Binding(get: { state.form.isPublic }, set: { context.send(.setPublic($0)) })) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(CreateText.text("general_visibility"))
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.text)
                Text(CreateText.text("general_visibility_hint"))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
        .tint(theme.colors.backgroundBrandBold)
        .disabled(!context.isEnabled)
        GeneralNotice(text: CreateText.text("general_moderation_notice"))
    }

    private var genreLabel: some View {
        let name = Text(CreateText.text("general_genres"))
        let required = Text(verbatim: " *").foregroundStyle(theme.colors.textDanger)
        let limit = Text(CreateText.format("general_genres_max", GeneralStoryForm.genreMax))
            .foregroundStyle(theme.colors.textSubtle)
        return Text("\(name)\(required) \(limit)")
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 장르 검색 입력의 초점 값입니다.
enum GeneralSearchField: Hashable {
    case genre
}
