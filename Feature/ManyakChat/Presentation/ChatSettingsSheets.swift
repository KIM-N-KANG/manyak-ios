import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅 응답 시트입니다. 모델은 이름, 이프 배지, 설명을 담은 체크 표시 목록에서 하나를 고르고 긴 응답은 스위치로 켭니다.
///
/// 모델을 고르면 화면이 시트를 바로 닫고, 긴 응답은 시트를 연 채 바꿉니다.
struct ChatResponseSheet: View {
    @Environment(\.manyakTheme) private var theme

    let models: [ChatModel]
    let selectedCode: String?
    let longResponse: Bool
    let trials: Trials?
    let onIntent: (ChatSettingsIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            ChatSettingsGroup(ChatText.modelGroup) {
                ForEach(models, id: \.code) { model in
                    if model.code != models.first?.code { Divider() }
                    modelRow(model)
                }
            }
            ChatSettingsGroup(ChatText.responseLengthGroup) {
                ChatSettingRow(
                    icon: .ruler,
                    label: ChatText.longResponse,
                    description: ChatText.longResponseDescription,
                    isOn: longResponse
                ) { onIntent(.setLongResponse($0)) }
            }
        }
    }

    private func modelRow(_ model: ChatModel) -> some View {
        let isSelected = model.code == selectedCode
        let cost = ChatTurnCost.turnItem(model: model, trials: trials)
        return Button {
            onIntent(.selectModel(code: model.code))
        } label: {
            HStack(spacing: theme.spacing.component) {
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    ChatAdaptiveStack(spacing: theme.spacing.compact) {
                        Text(model.name)
                            .manyakTextStyle(theme.typography.bodyLargeStrong)
                            .foregroundStyle(theme.colors.text)
                            .chatCapCentered(theme.typography.bodyLargeStrong)
                        ChatCostBadge(item: cost)
                    }
                    if let description = ChatText.modelDescription(code: model.code) {
                        Text(description)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(ManyakIcon.check)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.text)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.vertical, theme.spacing.gutter)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 채팅 설정 시트입니다. 기기 설정 세 가지를 스위치로 바꾸고 바꿔도 시트를 연 채 둡니다.
///
/// 실시간 이미지 안내가 열리면 시트 내용 전체를 덮개로 덮고 실시간 이미지 행만 뚫어 둡니다. 뚫린 스위치는 실제
/// 설정을 바꾸고, 바꾸거나 확인이나 덮개를 누르면 안내만 닫습니다.
struct ChatSettingsSheetContent: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let realtimeImage: Bool
    let choicesEnabled: Bool
    let blockInput: Bool
    let isImageGuidePresented: Bool
    /// 실시간 이미지 비용입니다. 이미지 체험이 남았으면 적용가는 0입니다.
    let imageCost: ChatCostItem?
    /// 이미지 체험을 다 써서 실패 시 취소 안내 버튼을 둡니다.
    let showsImageNotice: Bool
    let onIntent: (ChatSettingsIntent) -> Void

    private static let imageRowID = "realtimeImageRow"

    var body: some View {
        // 시트의 스크롤 영역 안에서 찾으므로 안내가 열리면 큰 글자에서도 행과 카드가 보이도록 행을 위로 올립니다.
        ScrollViewReader { reader in
            content
                .onChange(of: isImageGuidePresented, initial: true) { _, presented in
                    guard presented else { return }
                    withAnimation(
                        reduceMotion ? nil : .easeOut(duration: Double(theme.motion.nudgeDimEnterMillis) / 1000)
                    ) {
                        // 맨 위에 맞추면 행 제목이 시트 머리글 아래로 들어가므로 조금 내려 둡니다.
                        reader.scrollTo(Self.imageRowID, anchor: UnitPoint(x: 0.5, y: 0.15))
                    }
                }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            ChatSettingsGroup(ChatText.featuresGroup) {
                ChatSettingRow(
                    icon: .aiImage,
                    label: ChatText.realtimeImage,
                    description: ChatText.realtimeImageDescription,
                    isOn: realtimeImage
                ) {
                    onIntent(.setRealtimeImage($0))
                } accessory: {
                    if showsImageNotice {
                        // 안내 중에는 강조한 스위치와 카드만 누를 수 있습니다.
                        ChatImageNoticeButton()
                            .disabled(isImageGuidePresented)
                            .accessibilityHidden(isImageGuidePresented)
                    }
                    if let imageCost {
                        ChatCostBadge(item: imageCost)
                    }
                }
                .anchorPreference(key: ImageGuideBounds.self, value: .bounds) { ImageGuideBounds.Value(row: $0) }
                .id(Self.imageRowID)
                Divider()
                ChatSettingRow(
                    icon: .aiChat,
                    label: ChatText.choicesSetting,
                    description: ChatText.choicesSettingDescription,
                    isOn: choicesEnabled
                ) { onIntent(.setChoices($0)) }
                .accessibilityHidden(isImageGuidePresented)
            }
            ChatSettingsGroup(ChatText.inputModeGroup) {
                ChatSettingRow(
                    icon: .form,
                    label: ChatText.blockInput,
                    description: ChatText.blockInputDescription,
                    isOn: blockInput
                ) { onIntent(.setBlockInput($0)) }
            }
            .accessibilityHidden(isImageGuidePresented)
        }
        .overlayPreferenceValue(ImageGuideBounds.self) { bounds in
            GeometryReader { proxy in
                if isImageGuidePresented, let row = bounds.row {
                    guide(
                        highlight: highlight(row: row, boxes: bounds.boxes, in: proxy),
                        in: proxy.size,
                        visible: proxy.bounds(of: .scrollView(axis: .vertical))
                    )
                }
            }
            .animation(
                reduceMotion
                    ? nil
                    : .easeOut(
                        duration: Double(
                            isImageGuidePresented ? theme.motion.nudgeDimEnterMillis : theme.motion.nudgeExitMillis
                        ) / 1000
                    ),
                value: isImageGuidePresented
            )
        }
    }

    /// 강조는 실시간 이미지 행이 차지한 묶음 상자 칸 그대로입니다. 가로는 행을 담은 상자의 양 끝, 세로는 행의 위아래 끝이고
    /// 네 모서리를 상자와 같게 둥급니다. 그려진 자리에서 재므로 글자 크기나 기기 폭이 바뀌어도 어긋나지 않습니다.
    private func highlight(
        row anchor: Anchor<CGRect>,
        boxes: [Anchor<CGRect>],
        in proxy: GeometryProxy
    ) -> CGRect {
        let row = proxy[anchor]
        let box = boxes.map { proxy[$0] }.first { $0.contains(CGPoint(x: row.midX, y: row.midY)) } ?? row
        return CGRect(x: box.minX, y: row.minY, width: box.width, height: row.height)
    }

    /// 덮개는 내용 바깥 여백까지 덮고 시트의 스크롤 영역이 자릅니다.
    /// `visible`은 시트 스크롤 영역에서 지금 보이는 범위입니다. 카드는 그 아래 끝을 넘지 않고 넘치는 글만 카드 안에서 스크롤합니다.
    private func guide(highlight: CGRect, in size: CGSize, visible: CGRect?) -> some View {
        let gutter = theme.spacing.sheetGutter
        let cover = Path { path in
            // 위아래로 내용 높이만큼 넉넉히 넓혀 아래 여백과 스크롤 영역 끝까지 덮습니다.
            path.addRect(CGRect(origin: .zero, size: size).insetBy(dx: -gutter, dy: -size.height))
            path.addPath(theme.shapes.groupedRow.path(in: highlight))
        }
        return ZStack(alignment: .topLeading) {
            cover
                .fill(theme.colors.tourScrim, style: FillStyle(eoFill: true))
                .contentShape(cover, eoFill: true)
                .onTapGesture { onIntent(.closeImageGuide) }
                .accessibilityHidden(true)
            ChatImageGuideCard { onIntent(.closeImageGuide) }
                .frame(width: highlight.width)
                .frame(
                    maxHeight: max(
                        (visible?.maxY ?? size.height) - highlight.maxY - theme.spacing.component * 2,
                        theme.sizes.minimumTouchTarget
                    )
                )
                .fixedSize(horizontal: false, vertical: true)
                .offset(x: highlight.minX, y: highlight.maxY + theme.spacing.component)
                // 카드는 덮개가 반쯤 나타났을 때 따로 나타납니다.
                .transition(
                    .asymmetric(
                        insertion: .opacity.animation(
                            reduceMotion
                                ? nil
                                : .easeOut(duration: Double(theme.motion.nudgeCardEnterMillis) / 1000)
                                    .delay(Double(theme.motion.nudgeCardDelayMillis) / 1000)
                        ),
                        removal: .opacity
                    )
                )
        }
        .transition(.opacity)
        // VoiceOver의 두 손가락 문지르기는 뒤로가기처럼 안내만 닫습니다.
        .accessibilityAction(.escape) { onIntent(.closeImageGuide) }
    }
}

/// 실시간 이미지 행과 설정 묶음 상자들의 자리입니다. 안내가 행을 담은 상자 칸을 뚫고 바로 아래에 카드를 둡니다.
private struct ImageGuideBounds: PreferenceKey {
    struct Value {
        var row: Anchor<CGRect>?
        var boxes: [Anchor<CGRect>] = []
    }

    static let defaultValue = Value()

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.row = value.row ?? next.row
        value.boxes += next.boxes
    }
}

/// 실시간 이미지 안내 카드입니다. 제목, 설명과 오른쪽 아래 확인입니다.
private struct ChatImageGuideCard: View {
    @Environment(\.manyakTheme) private var theme

    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            ViewThatFits(in: .vertical) {
                message
                ScrollView { message }
            }
            HStack {
                Spacer(minLength: 0)
                Button(action: onConfirm) {
                    Text(ChatText.imageGuideConfirm)
                        .manyakTextStyle(theme.typography.labelSmall)
                        .foregroundStyle(theme.colors.textInverse)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(theme.colors.backgroundBrandBold)
            }
        }
        .padding(theme.spacing.gutter)
        // 바로 위 강조한 칸과 나란히 보이므로 모서리가 같습니다.
        .background(theme.colors.surfaceRaised, in: theme.shapes.groupedRow)
        // 다크에서 덮개와 카드 바탕의 명암 차가 작아 경계를 한 줄 긋습니다.
        .overlay(theme.shapes.groupedRow.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth))
        .accessibilityElement(children: .contain)
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(ChatText.imageGuideTitle)
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.text)
            Text(ChatText.imageGuideDescription)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 이미지 체험을 다 쓴 회원에게 실패한 이미지의 이프가 취소된다고 알리는 버튼입니다.
private struct ChatImageNoticeButton: View {
    @Environment(\.manyakTheme) private var theme
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(ManyakIcon.info)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
                .frame(minWidth: theme.sizes.controlSmall, minHeight: theme.sizes.controlSmall)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ChatText.realtimeImageNotice)
        .popover(isPresented: $isPresented) {
            Text(ChatText.realtimeImageNoticeMessage)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, theme.spacing.component)
                .padding(.vertical, theme.spacing.compact)
                .frame(width: theme.sizes.popoverWidth)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// 설정 묶음입니다. 위에 묶음 이름을 두고 행을 한 상자에 담아 설정 앱의 묶은 목록처럼 보입니다.
private struct ChatSettingsGroup<Content: View>: View {
    @Environment(\.manyakTheme) private var theme

    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(title)
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtle)
                .padding(.horizontal, theme.spacing.controlHorizontal)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, theme.spacing.controlHorizontal)
                .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
                // 안의 행이 알린 자리를 지우지 않도록 덧붙입니다.
                .transformAnchorPreference(key: ImageGuideBounds.self, value: .bounds) { $0.boxes.append($1) }
        }
    }
}

/// 아이콘, 라벨과 설명, 오른쪽 시스템 스위치의 행입니다. VoiceOver는 스위치 하나로 라벨, 설명과 켜짐을 읽습니다.
private struct ChatSettingRow<Accessory: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let icon: ManyakIcon
    let label: String
    let description: String
    let isOn: Bool
    let onChange: (Bool) -> Void
    @ViewBuilder let accessory: Accessory

    init(
        icon: ManyakIcon,
        label: String,
        description: String,
        isOn: Bool,
        onChange: @escaping (Bool) -> Void,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) {
        self.icon = icon
        self.label = label
        self.description = description
        self.isOn = isOn
        self.onChange = onChange
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: theme.spacing.component) {
            // 접근성 크기에서는 아이콘을 빼고 비용을 라벨 아래로 내려 라벨이 쓸 폭을 남깁니다.
            if !dynamicTypeSize.isAccessibilitySize {
                Image(icon)
                    .resizable()
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                ChatAdaptiveStack(spacing: theme.spacing.dense) {
                    Text(label)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.text)
                        .chatCapCentered(theme.typography.bodyLarge)
                        .accessibilityHidden(true)
                    accessory
                }
                Text(description)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(label, isOn: Binding(get: { isOn }, set: onChange))
                .fixedSize()
                .labelsHidden()
                .tint(theme.colors.backgroundBrandBold)
                .accessibilityLabel(label)
                .accessibilityHint(description)
        }
        .padding(.vertical, theme.spacing.compact)
        .frame(minHeight: theme.sizes.control)
    }
}

extension View {
    /// 옆에 나란히 둔 배지와 버튼이 글자 높이의 가운데에 오도록 이 글자의 세로 가운데를 첫 줄 대문자 높이의 가운데로 옮깁니다.
    /// 글자 틀 아래쪽에는 내림 자리가 있어 틀 가운데에 맞추면 배지가 글자보다 아래로 처져 보입니다.
    fileprivate func chatCapCentered(_ style: ManyakTextStyle) -> some View {
        modifier(CapCenteredText(style: style))
    }
}

private struct CapCenteredText: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let style: ManyakTextStyle

    func body(content: Content) -> some View {
        let size = style.metrics(for: dynamicTypeSize).size
        let capHeight = UIFont(name: style.face.rawValue, size: size)?.capHeight ?? size * 0.7
        content.alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] - capHeight / 2 }
    }
}

/// 한 줄에 나란히 두다가 접근성 크기에서는 위아래로 쌓습니다. 라벨 옆의 비용이 라벨을 한 글자씩 꺾지 않게 합니다.
struct ChatAdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}
