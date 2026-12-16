import SwiftUI

/// 채움 버튼입니다. 시스템 버튼 스타일 위에 브랜드 색과 글자 토큰을 입힙니다.
///
/// 주 동작과 파괴 동작은 `.borderedProminent`, 중립은 `.bordered`입니다. 하단 고정 막대(`manyakBottomBar`)처럼 본문
/// 위에 떠 있는 자리에서는 같은 색의 Liquid Glass 버튼(`.glassProminent`, `.glass`)입니다. 모양, 높이와 눌림은
/// 시스템이 줍니다. 비활성은 재질과 역할에 상관없이 불투명한 backgroundDisabled 채움 바탕에 textSubtlest 문구입니다.
/// 처리 중에는 비활성이 함께 걸려 있어도 누를 수 없을 뿐 역할 바탕을 유지하고, 문구 자리 가운데에 스피너를 두며 버튼
/// 크기, 색과 VoiceOver 이름은 그대로입니다. 회색 상자(`manyakOnNeutralBox()`) 안의 중립 버튼은 상자보다 밝은
/// backgroundOnNeutral 바탕에 borderInputSubtle 테두리입니다.
public struct ManyakButton: View {
    public enum Role: Sendable {
        /// 주 동작. 바탕 brand
        case primary
        /// 무언가를 잃는 동작. 바탕 backgroundDangerBold
        case destructive
        /// 실패 자리의 다시 시도와 보조 동작. 시스템 회색 바탕에 text 글자. 회색 상자 안에서는 상자보다 밝은 바탕
        case neutral
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.manyakButtonMaterial) private var material
    @Environment(\.manyakIsOnNeutralBox) private var isOnNeutralBox
    // 시스템 버튼은 큰 글자에서 글자만 키우고 위아래 여백은 거의 그대로라, 늘어난 비율만큼 위아래 여백을 더합니다.
    // 기본 크기에서는 0입니다. 좌우는 더하지 않습니다(나란한 버튼의 문구가 한 글자씩 줄을 바꿉니다).
    @ScaledMetric(relativeTo: .footnote) private var textScale: CGFloat = 1

    private let label: String
    private let icon: ManyakIcon?
    private let role: Role
    private let isInProgress: Bool
    private let fillsWidth: Bool
    private let fillsHeight: Bool
    private let controlSize: ControlSize
    private let action: () -> Void

    /// - Parameters:
    ///   - icon: 문구 앞에 두는 아이콘입니다.
    ///   - fillsHeight: 주어진 높이를 채웁니다. 입력창이나 옆 버튼과 높이를 맞출 때 부모에
    ///     `fixedSize(horizontal: false, vertical: true)`를 함께 둡니다.
    ///   - controlSize: 시스템 버튼 크기입니다. 콘텐츠 안 작은 버튼은 `.small`을 씁니다.
    public init(
        _ label: String,
        icon: ManyakIcon? = nil,
        role: Role = .primary,
        isInProgress: Bool = false,
        fillsWidth: Bool = false,
        fillsHeight: Bool = false,
        controlSize: ControlSize = .large,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.icon = icon
        self.role = role
        self.isInProgress = isInProgress
        self.fillsWidth = fillsWidth
        self.fillsHeight = fillsHeight
        self.controlSize = controlSize
        self.action = action
    }

    public var body: some View {
        styled(
            Button(role: buttonRole) {
                // 처리 중과 칠한 비활성은 시스템 버튼을 활성으로 두고 그리므로 `disabled` 대신 여기서 막습니다.
                guard isEnabled, !isInProgress else { return }
                action()
            } label: {
                content
                    .opacity(isInProgress ? 0 : 1)
                    .overlay {
                        if isInProgress {
                            ManyakProgressView(controlSize: .small, tint: contentColor)
                        }
                    }
                    .padding(.vertical, theme.spacing.inline * extraScale)
                    .frame(maxWidth: fillsWidth ? .infinity : nil, maxHeight: fillsHeight ? .infinity : nil)
                    // 시스템 small, regular 크기는 보이는 높이만큼만 눌리므로 터치 영역을 44pt까지 넓힙니다.
                    .manyakMinimumTouchTarget()
            }
        )
        .overlay {
            if raisesOnNeutral {
                Capsule().strokeBorder(theme.colors.borderInputSubtle, lineWidth: theme.sizes.borderWidth)
                    .allowsHitTesting(false)
            }
        }
        // 시스템 비활성 바탕은 반투명이라 유리 시트나 하단 유리 막대 위에서는 뒤 화면 색이 비치고 글자가 묻힙니다.
        // 시스템 채움 버튼의 활성 모양에 불투명한 backgroundDisabled를 칠하며, 누르기는 아래에서 막습니다.
        .environment(\.isEnabled, true)
        .tint(looksDisabled ? theme.colors.backgroundDisabled : tint)
        // 테두리를 바탕과 같은 모양에 맞춥니다.
        .buttonBorderShape(raisesOnNeutral ? .capsule : .automatic)
        .controlSize(controlSize)
        .allowsHitTesting(!blocksTouches)
        // 하단 막대처럼 본문이 뒤로 지나가는 자리에서 막은 누름이 뒤 본문으로 새지 않게 받아 버립니다.
        .overlay {
            if blocksTouches {
                Color.clear.contentShape(.rect).onTapGesture {}
            }
        }
        // 보이는 바탕은 그대로 두고 VoiceOver에는 비활성과 처리 중을 비활성으로 알립니다.
        .accessibilityRepresentation {
            Button(label, role: buttonRole, action: action)
                .disabled(!isEnabled || isInProgress)
        }
    }

    private var buttonRole: ButtonRole? { role == .destructive ? .destructive : nil }

    private var extraScale: CGFloat { max(0, textScale - 1) }

    private var content: some View {
        HStack(spacing: theme.spacing.inline) {
            if let icon {
                Image(icon)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: labelStyle)
                    .accessibilityHidden(true)
            }
            Text(label)
                .manyakTextStyle(labelStyle)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(contentStyle)
    }

    /// 비활성 모양으로 보이는지입니다. 처리 중에는 비활성이 함께 걸려 있어도 역할 바탕 위 스피너를 보입니다.
    private var looksDisabled: Bool { !isEnabled && !isInProgress }

    /// 처리 중이거나 칠한 비활성이라 시스템 버튼에 누름을 주지 않는지입니다.
    private var blocksTouches: Bool { isInProgress || looksDisabled }

    /// 회색 상자 안의 활성 중립 채움 버튼이라 상자보다 밝은 바탕을 칠하는지입니다.
    private var raisesOnNeutral: Bool { isOnNeutralBox && role == .neutral && material == .solid && !looksDisabled }

    private var contentStyle: Color {
        // 칠한 비활성 바탕 위 문구는 흐리되 무슨 버튼인지 읽혀야 하므로 textDisabled(3:1 미만) 대신 textSubtlest입니다.
        looksDisabled ? theme.colors.textSubtlest : theme.colors[keyPath: contentColor]
    }

    private var isSmall: Bool { controlSize == .small || controlSize == .mini }

    private var labelStyle: ManyakTextStyle { isSmall ? theme.typography.labelSmall : theme.typography.labelLarge }

    @ViewBuilder
    private func styled(_ button: some View) -> some View {
        switch (material, role) {
        // 비활성은 재질과 역할에 상관없이 같은 채움 모양입니다. 중립 버튼의 `.bordered`는 tint를 옅게 깔아 칠한 바탕도
        // 비치고, 유리 버튼은 칠한 바탕을 유리로 덮으므로 채움 모양으로 칠합니다. 채움 주 동작이 켜지고 꺼질 때 버튼을
        // 새로 만들지 않도록 한 분기에 둡니다.
        case (.solid, .primary), (.solid, .destructive),
            (_, _) where looksDisabled || raisesOnNeutral:
            button.buttonStyle(.borderedProminent)
        case (.solid, .neutral): button.buttonStyle(.bordered)
        case (.glass, .primary), (.glass, .destructive): button.buttonStyle(.glassProminent)
        case (.glass, .neutral): button.buttonStyle(.glass)
        }
    }

    private var tint: Color? {
        switch role {
        case .primary: theme.colors.brand
        case .destructive: theme.colors.backgroundDangerBold
        // 시스템 `.bordered`는 바탕을 tint의 옅은 색으로 칠하므로 글자색을 주면 회색 바탕이 됩니다.
        // 유리 중립 버튼은 색을 입히지 않은 맑은 유리입니다.
        case .neutral where raisesOnNeutral: theme.colors.backgroundOnNeutral
        case .neutral: material == .glass ? nil : theme.colors.text
        }
    }

    private var contentColor: KeyPath<ManyakColors, Color> {
        switch role {
        case .primary, .destructive: \.textInverse
        case .neutral: \.text
        }
    }
}

/// 회색 상자 안에 나란히 두는 작은 캡슐 버튼입니다. 잔액 카드의 내역과 충전처럼 상자 안의 동작에 씁니다.
///
/// 보이는 높이는 `controlInset`이고 터치 영역은 44pt입니다. 주 동작은 brand 바탕이고, 보조 동작은 상자보다 한 단계 밝은
/// backgroundOnNeutral 바탕에 borderInputSubtle 테두리입니다. 회색 상자 위에 시스템 회색 버튼을 겹치면 진해 보여 따로
/// 둡니다. 큰 글자에서는 글자만큼 높아집니다.
public struct ManyakInsetButton: View {
    public enum Role: Sendable {
        /// 주 동작. 바탕 brand, 글자 textInverse
        case primary
        /// 보조 동작. 바탕 backgroundOnNeutral, 테두리 borderInputSubtle, 글자 text
        case neutral
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let label: String
    private let role: Role
    private let action: () -> Void

    public init(_ label: String, role: Role = .primary, action: @escaping () -> Void) {
        self.label = label
        self.role = role
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.inline)
                .frame(minHeight: theme.sizes.controlInset)
                .background(fill, in: theme.shapes.pill)
                .overlay {
                    if role == .neutral {
                        theme.shapes.pill.strokeBorder(
                            theme.colors.borderInputSubtle,
                            lineWidth: theme.sizes.borderWidth
                        )
                    }
                }
        }
        .buttonStyle(.manyakPressable(theme.shapes.pill))
    }

    private var fill: Color {
        guard isEnabled else { return theme.colors.backgroundDisabled }
        return switch role {
        case .primary: theme.colors.brand
        case .neutral: theme.colors.backgroundOnNeutral
        }
    }

    private var foreground: Color {
        // 채움 버튼의 비활성과 같은 문구 색입니다.
        guard isEnabled else { return theme.colors.textSubtlest }
        return switch role {
        case .primary: theme.colors.textInverse
        case .neutral: theme.colors.text
        }
    }
}

/// 바탕 없는 글자 버튼입니다. 닫기는 `.subtle`, 진입과 재시도는 `.brand`입니다. 위험 안내처럼 색 바탕 위에서는
/// 강조색 대신 `.neutral`을 씁니다. 눌림은 시스템 `.borderless`가 줍니다.
public struct ManyakTextButton: View {
    public enum Tone: Sendable {
        case subtle
        /// 주 동작 바로 아래에 두는 보조 길처럼 가장 약하게 보여야 하는 버튼입니다.
        case subtlest
        case brand
        case neutral
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let label: String
    private let tone: Tone
    private let fillsWidth: Bool
    private let action: () -> Void

    public init(_ label: String, tone: Tone = .brand, fillsWidth: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.tone = tone
        self.fillsWidth = fillsWidth
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(foreground)
                .multilineTextAlignment(.center)
                .padding(.vertical, theme.spacing.compact)
                .padding(.horizontal, theme.spacing.component)
                .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: theme.sizes.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    private var foreground: Color {
        guard isEnabled else { return theme.colors.textDisabled }
        return switch tone {
        case .subtle: theme.colors.textSubtle
        case .subtlest: theme.colors.textSubtlest
        case .brand: theme.colors.textBrand
        case .neutral: theme.colors.text
        }
    }
}

/// 라벨 없는 아이콘 버튼입니다. 보이는 크기가 44pt보다 작아도 터치 영역은 44pt입니다.
public struct ManyakIconButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let icon: ManyakIcon
    private let accessibilityName: String
    private let size: CGFloat?
    private let iconSize: CGFloat?
    private let scaledLike: ManyakTextStyle?
    private let tint: KeyPath<ManyakColors, Color>
    private let action: () -> Void

    /// - Parameters:
    ///   - accessibilityName: VoiceOver가 읽는 이름입니다. 문구는 쓰는 도메인이 정합니다.
    ///   - size: 보이는 한 변입니다. 기본은 control 48pt입니다.
    ///   - iconSize: 아이콘 한 변입니다. 기본은 icon 20pt입니다.
    ///   - scaledLike: 아이콘이 글자 크기 설정을 따라 함께 커질 기준 글자 역할입니다. 아이콘과 나란한 글자의 역할을
    ///     넘깁니다. 틀은 아이콘이 커진 만큼만 넓어져 안쪽 여백이 유지됩니다. 시스템 막대처럼 크기가 고정된 자리와
    ///     사진 위에 떠 있는 조작은 `nil`로 둡니다.
    ///   - tint: 아이콘 색 토큰입니다. 비활성이면 textDisabled로 칠합니다.
    public init(
        _ icon: ManyakIcon,
        accessibilityName: String,
        size: CGFloat? = nil,
        iconSize: CGFloat? = nil,
        scaledLike: ManyakTextStyle?,
        tint: KeyPath<ManyakColors, Color> = \.text,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.accessibilityName = accessibilityName
        self.size = size
        self.iconSize = iconSize
        self.scaledLike = scaledLike
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let baseIconSide = iconSize ?? theme.sizes.icon
        let iconSide = scaledLike?.scaled(baseIconSide, for: dynamicTypeSize) ?? baseIconSide
        let side = (size ?? theme.sizes.control) + iconSide - baseIconSide
        Button(action: action) {
            Image(icon)
                .resizable()
                .frame(width: iconSide, height: iconSide)
                .foregroundStyle(isEnabled ? theme.colors[keyPath: tint] : theme.colors.textDisabled)
                .frame(width: side, height: side)
        }
        .buttonStyle(.manyakPressable(Circle()))
        .accessibilityLabel(accessibilityName)
    }
}

/// 목록 카드 오른쪽 위의 더보기 아이콘입니다. 가로 점 셋이고 카드 제목 글자 크기를 따라 커집니다.
/// 색과 누르는 영역은 쓰는 쪽이 정합니다.
public struct ManyakCardMoreIcon: View {
    @Environment(\.manyakTheme) private var theme

    public init() {}

    public var body: some View {
        Image(ManyakIcon.moreHorizontal)
            .resizable()
            .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLargeStrong)
    }
}

extension View {
    /// 회색 상자(backgroundNeutral, surfaceGroupedRow) 안의 내용에 붙입니다. 안의 중립 `ManyakButton`이 상자와 같은 회색
    /// 대신 상자보다 밝은 backgroundOnNeutral 바탕과 borderInputSubtle 테두리로 그려져 상자와 구분됩니다.
    /// `ManyakInsetButton`의 보조 동작과 같은 색 규칙입니다.
    public func manyakOnNeutralBox() -> some View {
        environment(\.manyakIsOnNeutralBox, true)
    }
}

extension EnvironmentValues {
    @Entry var manyakIsOnNeutralBox = false
}
