import SwiftUI

/// 채움 버튼입니다. 눌림은 덮개 대신 배경만 바꿉니다.
///
/// 처리 중에는 누를 수 없고 문구 자리 가운데에 스피너를 두며 버튼 크기와 VoiceOver 이름은 그대로입니다.
public struct ManyakButton: View {
    public enum Role: Sendable {
        /// 주 동작. 배경 brand
        case primary
        /// 무언가를 잃는 동작. 배경 backgroundDangerBold
        case destructive
        /// 실패 자리의 다시 시도와 보조 동작. 배경 backgroundNeutral과 경계
        case neutral
    }

    private let label: String
    private let role: Role
    private let isInProgress: Bool
    private let fillsWidth: Bool
    private let action: () -> Void

    public init(
        _ label: String,
        role: Role = .primary,
        isInProgress: Bool = false,
        fillsWidth: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.role = role
        self.isInProgress = isInProgress
        self.fillsWidth = fillsWidth
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .opacity(isInProgress ? 0 : 1)
                .overlay {
                    if isInProgress {
                        ManyakProgressView(controlSize: .small, tint: role.contentColor)
                    }
                }
        }
        .buttonStyle(FilledButtonStyle(role: role, fillsWidth: fillsWidth, isInProgress: isInProgress))
        .disabled(isInProgress)
        .accessibilityLabel(label)
    }
}

private struct FilledButtonStyle: ButtonStyle {
    let role: ManyakButton.Role
    let fillsWidth: Bool
    let isInProgress: Bool

    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(
            role: role,
            fillsWidth: fillsWidth,
            isPressed: configuration.isPressed,
            isInProgress: isInProgress
        ) {
            configuration.label
        }
    }
}

private struct FilledButtonBody<Label: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let role: ManyakButton.Role
    let fillsWidth: Bool
    let isPressed: Bool
    let isInProgress: Bool
    @ViewBuilder let label: Label

    // 처리 중에는 누를 수 없지만 비활성 색으로 바꾸지 않아 스피너가 같은 버튼 안에서 돌게 합니다.
    private var showsEnabled: Bool { isEnabled || isInProgress }

    var body: some View {
        label
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(showsEnabled ? theme.colors[keyPath: role.contentColor] : theme.colors.textDisabled)
            .multilineTextAlignment(.center)
            .padding(.vertical, theme.spacing.compact)
            .padding(.horizontal, theme.spacing.component)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: theme.sizes.control)
            .background(background, in: theme.shapes.control)
            .overlay {
                if role == .neutral {
                    theme.shapes.control.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                }
            }
            .contentShape(theme.shapes.control)
    }

    private var background: Color {
        let colors = theme.colors
        guard showsEnabled else { return colors.backgroundDisabled }
        switch role {
        case .primary: return isPressed ? colors.backgroundBrandBold : colors.brand
        case .destructive: return isPressed ? colors.backgroundDangerBoldPressed : colors.backgroundDangerBold
        case .neutral: return isPressed ? colors.backgroundNeutralPressed : colors.backgroundNeutral
        }
    }
}

extension ManyakButton.Role {
    fileprivate var contentColor: KeyPath<ManyakColors, Color> {
        switch self {
        case .primary, .destructive: \.textInverse
        case .neutral: \.text
        }
    }
}

/// 배경 없는 글자 버튼입니다. 닫기는 `.subtle`, 진입과 재시도는 `.brand`입니다.
public struct ManyakTextButton: View {
    public enum Tone: Sendable {
        case subtle
        case brand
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
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.control))
    }

    private var foreground: Color {
        guard isEnabled else { return theme.colors.textDisabled }
        return switch tone {
        case .subtle: theme.colors.textSubtle
        case .brand: theme.colors.textBrand
        }
    }
}

/// 라벨 없는 아이콘 버튼입니다. 보이는 크기가 44pt보다 작아도 터치 영역은 44pt입니다.
public struct ManyakIconButton: View {
    public enum Corner: Sendable {
        /// 콘텐츠 안 32pt 이하 버튼
        case menuItem
        /// 옆 버튼과 짝인 큰 버튼
        case control
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let icon: ManyakIcon
    private let accessibilityName: String
    private let size: CGFloat?
    private let iconSize: CGFloat?
    private let corner: Corner
    private let tint: KeyPath<ManyakColors, Color>
    private let action: () -> Void

    /// - Parameters:
    ///   - accessibilityName: VoiceOver가 읽는 이름입니다. 문구는 쓰는 도메인이 정합니다.
    ///   - size: 보이는 한 변입니다. 기본은 control 48pt입니다.
    ///   - iconSize: 아이콘 한 변입니다. 기본은 icon 20pt입니다.
    ///   - tint: 아이콘 색 토큰입니다. 비활성이면 textDisabled로 칠합니다.
    public init(
        _ icon: ManyakIcon,
        accessibilityName: String,
        size: CGFloat? = nil,
        iconSize: CGFloat? = nil,
        corner: Corner = .menuItem,
        tint: KeyPath<ManyakColors, Color> = \.text,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.accessibilityName = accessibilityName
        self.size = size
        self.iconSize = iconSize
        self.corner = corner
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        let side = size ?? theme.sizes.control
        let iconSide = iconSize ?? theme.sizes.icon
        let shape = corner == .menuItem ? theme.shapes.menuItem : theme.shapes.control
        Button(action: action) {
            Image(icon)
                .resizable()
                .frame(width: iconSide, height: iconSide)
                .foregroundStyle(isEnabled ? theme.colors[keyPath: tint] : theme.colors.textDisabled)
                .frame(width: side, height: side)
        }
        .buttonStyle(.manyakPressedOverlay(shape))
        .accessibilityLabel(accessibilityName)
    }
}
