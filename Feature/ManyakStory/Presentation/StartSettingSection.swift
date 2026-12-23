import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅 시작 상황 구획입니다. 상황 이름 고르기, 고른 상황의 설명과 그 상황의 엔딩 이름을 둡니다.
///
/// 고를 것이 하나뿐이어도 고르기 칸을 그려 스토리마다 이 자리 모양이 달라지지 않게 합니다.
struct StartSettingSection: View {
    @Environment(\.manyakTheme) private var theme

    let personas: [Persona]
    let selectedPersona: Persona?
    let onSelectPersona: (String?) -> Void
    let onCreatePersona: () -> Void
    let settings: [StoryDetail.StartSetting]
    let selected: StoryDetail.StartSetting
    let onSelect: (String) -> Void
    let onOpenImage: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            group(StoryDetailText.persona, info: (StoryDetailText.personaInfo, StoryDetailText.personaInfoTooltip)) {
                PersonaSelect(
                    personas: personas,
                    selected: selectedPersona,
                    onSelect: onSelectPersona,
                    onCreate: onCreatePersona
                )
            }
            group(
                StoryDetailText.settingName,
                info: (StoryDetailText.settingNameInfo, StoryDetailText.settingNameInfoTooltip)
            ) {
                StartSettingSelect(settings: settings, selected: selected, onSelect: onSelect)
            }
            group(StoryDetailText.situation, info: nil) {
                StoryPassageView(content: selected.startSituation, onOpenImage: onOpenImage)
            }
            if !selected.endings.isEmpty {
                group(StoryDetailText.endings, info: (StoryDetailText.endingsInfo, StoryDetailText.endingsInfoTooltip))
                {
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        ForEach(Array(selected.endings.enumerated()), id: \.offset) { _, ending in
                            Text(ending)
                                .manyakTextStyle(theme.typography.bodyMedium)
                                .foregroundStyle(theme.colors.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, theme.spacing.controlHorizontal)
                                .padding(.vertical, theme.spacing.controlVertical)
                                .frame(minHeight: theme.sizes.input)
                                // 높이와 테두리는 위 고르기 칸과 같고, 누를 수 없는 칸이라 바탕만 회색입니다.
                                // 한 줄이면 캡슐로 보이고, 긴 이름이 줄을 바꿔도 모서리가 글자를 파고들지 않습니다.
                                .background(theme.colors.backgroundNeutral, in: theme.shapes.textArea)
                                .overlay {
                                    theme.shapes.textArea.strokeBorder(
                                        theme.colors.border,
                                        lineWidth: theme.sizes.inputBorderWidth
                                    )
                                }
                        }
                    }
                }
            }
        }
    }

    private func group<Content: View>(
        _ title: String,
        info: (name: String, tooltip: String)?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            HStack(spacing: theme.spacing.inline) {
                Text(title)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                if let info {
                    StoryInfoTooltipButton(name: info.name, tooltip: info.tooltip)
                }
            }
            content()
        }
    }
}

/// 라벨 옆 안내 버튼입니다. 누르면 말풍선으로 짧은 설명을 보입니다.
struct StoryInfoTooltipButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isPresented = false

    let name: String
    let tooltip: String

    var body: some View {
        let iconSide = theme.typography.bodyLargeStrong.scaled(theme.sizes.iconSmall, for: dynamicTypeSize)
        Button {
            isPresented = true
        } label: {
            Image(ManyakIcon.info)
                .resizable()
                .frame(width: iconSide, height: iconSide)
                .foregroundStyle(theme.colors.textSubtle)
                .contentShape(.rect.inset(by: -max(0, theme.sizes.minimumTouchTarget - iconSide) / 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .popover(isPresented: $isPresented) {
            Text(tooltip)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(theme.spacing.component)
                .frame(maxWidth: theme.sizes.tourCardWidth)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// 페르소나 고르기 칸입니다. 기본 주인공, 내 페르소나 순서의 시스템 메뉴이고 끝에 따로 묶은 "페르소나 생성하기"를
/// 둡니다. 생성 자체로는 고른 주인공을 바꾸지 않습니다.
private struct PersonaSelect: View {
    let personas: [Persona]
    let selected: Persona?
    let onSelect: (String?) -> Void
    let onCreate: () -> Void

    var body: some View {
        ManyakSelectField(
            StoryDetailText.personaSelect,
            choices: [ManyakChoice(String?.none, label: StoryDetailText.personaDefault)]
                + personas.map { ManyakChoice(Optional($0.id), label: $0.name) },
            selection: selected?.id,
            text: selected?.name ?? StoryDetailText.personaDefault,
            action: ManyakChoiceAction(StoryDetailText.personaCreate, icon: .add, action: onCreate),
            onSelect: onSelect
        )
    }
}

/// 시작 상황 고르기 칸입니다. 상황 이름의 시스템 메뉴입니다.
private struct StartSettingSelect: View {
    let settings: [StoryDetail.StartSetting]
    let selected: StoryDetail.StartSetting
    let onSelect: (String) -> Void

    var body: some View {
        ManyakSelectField(
            StoryDetailText.settingSelect,
            choices: settings.map { ManyakChoice($0.id, label: $0.name) },
            selection: selected.id,
            text: selected.name,
            onSelect: onSelect
        )
    }
}

/// 이미지 마커가 섞인 상황 설명입니다. 글과 그림 사이는 28pt입니다.
struct StoryPassageView: View {
    @Environment(\.manyakTheme) private var theme

    let content: String
    let onOpenImage: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.passage + theme.spacing.compact) {
            ForEach(Array(ManyakPassage.segments(content).enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .text(let text):
                    Text(text)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .characterImage(let name, let url):
                    ManyakCharacterImage(name: name, imageURL: url, onOpen: onOpenImage)
                case .sceneImage(let url):
                    ManyakCharacterImage(name: nil, imageURL: url, onOpen: onOpenImage)
                }
            }
        }
    }
}
