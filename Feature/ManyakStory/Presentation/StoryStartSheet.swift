import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅 시작 시트입니다. 고른 페르소나와 시작 상황을 한 번 더 보이고 그 자리에서 바꾼 뒤 채팅 하나를 만듭니다.
///
/// 위쪽 막대에 제목과 닫기를 두고 본문은 설명, 페르소나와 시작 상황 카드, "채팅 시작하기" 순서입니다.
/// 한 번에 한 행만 펼치고 고르면 접힙니다. 만드는 동안 시트를 닫을 수 없고 버튼 자리에 스피너를 둡니다.
struct StoryStartSheet: View {
    @Environment(\.manyakTheme) private var theme

    let state: StoryDetailState
    let send: (StoryDetailIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            Text(StoryDetailText.sheetDescription)
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
            VStack(spacing: 0) {
                personaRow
                if let setting = state.selectedStartSetting, let settings = state.detail?.startSettings {
                    startSettingRow(setting, settings: settings)
                }
            }
            .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
            .clipShape(theme.shapes.groupedRow)
        }
        .animation(theme.motion.expand, value: state.expandedSheetRow)
        .allowsHitTesting(!state.isStartingChat)
        .manyakSheetContent(
            title: StoryDetailText.sheetTitle,
            isLocked: state.isStartingChat,
            onClose: close,
            actionsSpacing: theme.spacing.section
        ) {
            ManyakButton(StoryDetailText.sheetStart, isInProgress: state.isStartingChat, fillsWidth: true) {
                send(.startChat)
            }
            .allowsHitTesting(!state.isStartingChat)
            // 본문 끝에 놓일 때 펼친 카드와 같은 움직임으로 내려갑니다.
            .animation(theme.motion.expand, value: state.expandedSheetRow)
        }
    }

    private func close() {
        send(.closeStartSheet)
    }

    private var personaRow: some View {
        let selected = state.selectedPersona
        return VStack(alignment: .leading, spacing: 0) {
            SheetRowHeader(
                label: StoryDetailText.persona,
                value: selected?.name ?? StoryDetailText.personaDefault,
                detail: nil,
                isExpanded: state.expandedSheetRow == .persona,
                isExpandable: true
            ) { send(.toggleSheetRow(.persona)) }
            if state.expandedSheetRow == .persona {
                VStack(alignment: .leading, spacing: 0) {
                    ChoiceList(
                        choices: [(nil, StoryDetailText.personaDefault)] + state.personas.map { ($0.id, $0.name) },
                        selected: selected?.id,
                        onSelect: { send(.selectPersona($0)) }
                    )
                    theme.colors.border
                        .frame(height: theme.sizes.borderWidth)
                        .padding(.horizontal, theme.spacing.gutter)
                    Button {
                        send(.createPersona)
                    } label: {
                        HStack(spacing: theme.spacing.compact) {
                            Image(ManyakIcon.add)
                                .resizable()
                                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                            Text(StoryDetailText.personaCreate)
                                .manyakTextStyle(theme.typography.bodyLarge)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(theme.colors.textSubtle)
                        .padding(.horizontal, theme.spacing.gutter)
                        .frame(minHeight: theme.sizes.control)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.manyakPressable(Rectangle()))
                }
                .transition(.sheetRowSwap(theme.motion))
            }
        }
    }

    private func startSettingRow(
        _ setting: StoryDetail.StartSetting,
        settings: [StoryDetail.StartSetting]
    ) -> some View {
        let canExpand = settings.count > 1
        return VStack(alignment: .leading, spacing: 0) {
            SheetRowHeader(
                label: StoryDetailText.sheetStartSetting,
                value: setting.name,
                detail: Self.preview(setting.startSituation),
                isExpanded: state.expandedSheetRow == .startSetting,
                isExpandable: canExpand
            ) { if canExpand { send(.toggleSheetRow(.startSetting)) } }
            if canExpand, state.expandedSheetRow == .startSetting {
                ChoiceList(
                    choices: settings.map { ($0.id, $0.name) },
                    selected: setting.id,
                    onSelect: { id in
                        // 고르면 Store가 펼친 행을 접습니다.
                        if let id { send(.selectStartSetting(id: id)) }
                    }
                )
                .transition(.sheetRowSwap(theme.motion))
            }
        }
    }

    /// 상황 설명의 글 조각만 이어 붙인 미리보기입니다. 장면 그림 마커는 남기지 않습니다.
    static func preview(_ situation: String) -> String {
        ManyakPassage.segments(situation)
            .compactMap { segment in
                if case .text(let text) = segment { text } else { nil }
            }
            .joined(separator: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

/// 시트 카드의 행 머리입니다. 라벨 아래 값을 두고 펼칠 수 있으면 오른쪽에 꺾쇠를 둡니다.
/// 펼침이 반응이라 눌림 덮개를 두지 않습니다.
private struct SheetRowHeader: View {
    @Environment(\.manyakTheme) private var theme

    let label: String
    let value: String
    let detail: String?
    let isExpanded: Bool
    let isExpandable: Bool
    let action: () -> Void

    var body: some View {
        // 펼칠 것이 없는 행은 버튼이 아니라 글로 둡니다. 비활성 버튼이면 VoiceOver가 흐리게로 읽습니다.
        if isExpandable {
            Button(action: action) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
        } else {
            content
                .accessibilityElement(children: .combine)
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: theme.spacing.compact) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(label)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                if !isExpanded {
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        Text(value)
                            .manyakTextStyle(theme.typography.bodyLargeStrong)
                            .foregroundStyle(theme.colors.text)
                        if let detail, !detail.isEmpty {
                            Text(detail)
                                .manyakTextStyle(theme.typography.bodyMedium)
                                .foregroundStyle(theme.colors.textSubtle)
                                .lineLimit(2)
                        }
                    }
                    .transition(.sheetRowSwap(theme.motion))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isExpandable {
                Image(ManyakIcon.angleDown)
                    .resizable()
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.textSubtle)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
        }
        .padding(theme.spacing.gutter)
        .contentShape(.rect)
    }
}

/// 펼친 행의 선택지입니다. 고른 항목은 채움과 체크를 둡니다. 다섯 줄 반을 넘으면 목록 안에서 스크롤하고
/// 열 때 고른 항목이 보이게 둡니다.
private struct ChoiceList: View {
    @Environment(\.manyakTheme) private var theme

    let choices: [(id: String?, name: String)]
    let selected: String?
    let onSelect: (String?) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: theme.spacing.inline) {
                    ForEach(choices, id: \.id) { choice in
                        Button {
                            onSelect(choice.id)
                        } label: {
                            HStack(spacing: theme.spacing.compact) {
                                Text(choice.name)
                                    .manyakTextStyle(theme.typography.bodyLarge)
                                    .foregroundStyle(theme.colors.text)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if choice.id == selected {
                                    Image(ManyakIcon.check)
                                        .resizable()
                                        .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                                        .foregroundStyle(theme.colors.text)
                                }
                            }
                            .padding(.horizontal, theme.spacing.compact)
                            .padding(.vertical, theme.spacing.component)
                            .frame(minHeight: theme.sizes.control)
                            .background(
                                choice.id == selected ? theme.colors.overlayPressed : .clear,
                                in: theme.shapes.menuItem
                            )
                            .contentShape(theme.shapes.menuItem)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(choice.id == selected ? [.isSelected, .isButton] : .isButton)
                        .id(choice.id)
                    }
                }
                .padding(.horizontal, theme.spacing.compact)
                .padding(.bottom, theme.spacing.compact)
            }
            .frame(maxHeight: theme.sizes.choiceListMaxHeight)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear {
                // 고른 항목보다 두 칸 위부터 보입니다.
                let index = choices.firstIndex { $0.id == selected } ?? 0
                proxy.scrollTo(choices[max(0, index - 2)].id, anchor: .top)
            }
        }
    }
}

extension AnyTransition {
    /// 접힌 값과 펼친 선택지는 행 안의 같은 자리를 번갈아 씁니다. 둘이 겹쳐 보이지 않게 사라지는 쪽이 먼저 흐려지고
    /// 나타나는 쪽은 그 뒤에 드러납니다.
    fileprivate static func sheetRowSwap(_ motion: ManyakMotion) -> AnyTransition {
        let exit = Double(motion.elementExitMillis) / 1000
        let enter = Double(motion.elementEnterMillis) / 1000
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: enter).delay(exit)),
            removal: .opacity.animation(.easeOut(duration: exit))
        )
    }
}
