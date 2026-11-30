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
                                .frame(maxWidth: .infinity, minHeight: theme.sizes.input, alignment: .leading)
                                .padding(.horizontal, theme.spacing.controlHorizontal)
                                .padding(.vertical, theme.spacing.compact)
                                .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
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
        let width = max(theme.sizes.minimumTouchTarget, iconSide)
        Button {
            isPresented = true
        } label: {
            Image(ManyakIcon.info)
                .resizable()
                .frame(width: iconSide, height: iconSide)
                .foregroundStyle(theme.colors.textSubtle)
                .frame(width: width, height: iconSide)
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

/// 페르소나 고르기 칸입니다. 기본 주인공, 내 페르소나 순서이고 메뉴 끝에 "페르소나 생성하기"를 둡니다.
/// 생성 자체로는 고른 주인공을 바꾸지 않습니다.
private struct PersonaSelect: View {
    let personas: [Persona]
    let selected: Persona?
    let onSelect: (String?) -> Void
    let onCreate: () -> Void

    var body: some View {
        Menu {
            Picker(
                StoryDetailText.personaSelect,
                selection: Binding(get: { selected?.id }, set: onSelect)
            ) {
                Text(StoryDetailText.personaDefault).tag(String?.none)
                ForEach(personas) { persona in
                    Text(persona.name).tag(Optional(persona.id))
                }
            }
            Section {
                Button(action: onCreate) {
                    Label {
                        Text(StoryDetailText.personaCreate)
                    } icon: {
                        Image(ManyakIcon.add)
                    }
                }
            }
        } label: {
            SelectField(value: selected?.name ?? StoryDetailText.personaDefault)
        }
        .accessibilityLabel(StoryDetailText.personaSelect)
        .accessibilityValue(selected?.name ?? StoryDetailText.personaDefault)
    }
}

/// 시작 상황 고르기 칸입니다. 시스템 메뉴로 항목을 보이고 고른 항목에 체크를 둡니다.
private struct StartSettingSelect: View {
    @Environment(\.manyakTheme) private var theme

    let settings: [StoryDetail.StartSetting]
    let selected: StoryDetail.StartSetting
    let onSelect: (String) -> Void

    var body: some View {
        Menu {
            Picker(
                StoryDetailText.settingSelect,
                selection: Binding(get: { selected.id }, set: onSelect)
            ) {
                ForEach(settings) { setting in
                    Text(setting.name).tag(setting.id)
                }
            }
        } label: {
            SelectField(value: selected.name)
        }
        .accessibilityLabel(StoryDetailText.settingSelect)
        .accessibilityValue(selected.name)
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

/// 고르기 칸의 모양입니다. 고른 값과 오른쪽 꺾쇠를 둡니다.
private struct SelectField: View {
    @Environment(\.manyakTheme) private var theme

    let value: String

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Text(value)
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.text)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(ManyakIcon.angleDown)
                .resizable()
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
        }
        .padding(.horizontal, theme.spacing.controlHorizontal)
        .padding(.vertical, theme.spacing.controlVertical)
        .frame(minHeight: theme.sizes.control)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(theme.colors.borderInput, lineWidth: theme.sizes.inputBorderWidth)
        }
        .contentShape(theme.shapes.control)
    }
}
