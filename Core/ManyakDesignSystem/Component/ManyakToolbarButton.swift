import SwiftUI

/// 시스템 내비게이션 바와 툴바에 두는 아이콘 버튼입니다. `ToolbarItem` 안에만 둡니다.
///
/// 틀, 여백과 눌림 덮개를 두지 않습니다. 바탕(Liquid Glass), 44pt 터치 영역, 이웃 항목과의 간격과 눌림 반응은 시스템이
/// 줍니다. 콘텐츠 안 아이콘 버튼은 `ManyakIconButton`을 씁니다.
public struct ManyakToolbarButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let icon: ManyakIcon
    private let accessibilityName: String
    private let showsUnreadDot: Bool
    private let action: () -> Void

    /// - Parameters:
    ///   - accessibilityName: VoiceOver가 읽는 이름입니다. 문구는 쓰는 도메인이 정합니다.
    ///   - showsUnreadDot: 아이콘 오른쪽 위에 안 읽음 점을 둡니다. 점의 뜻은 이름 문구로 함께 전합니다.
    public init(
        _ icon: ManyakIcon,
        accessibilityName: String,
        showsUnreadDot: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.accessibilityName = accessibilityName
        self.showsUnreadDot = showsUnreadDot
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(icon)
                .resizable()
                .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
                .overlay(alignment: .topTrailing) {
                    if showsUnreadDot {
                        // 아이콘 윤곽과 겹치지 않게 점 중심을 아이콘 오른쪽 위 모서리에 둡니다.
                        Circle()
                            .fill(theme.colors.backgroundDangerBold)
                            .frame(width: theme.sizes.unreadDot, height: theme.sizes.unreadDot)
                            .offset(x: theme.sizes.unreadDot / 2, y: -theme.sizes.unreadDot / 2)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel(accessibilityName)
    }
}

/// 시스템 뒤로 버튼을 숨긴 화면이 대신 두는 왼쪽 버튼입니다. `ToolbarItem(placement: .topBarLeading)` 안에만 둡니다.
///
/// 떠나기 전에 확인을 받아야 하는 화면은 시스템 뒤로 버튼의 누르기를 가로챌 수 없어 이 버튼으로 바꿉니다. 바탕과 터치 영역은
/// 시스템이 줍니다.
public struct ManyakToolbarBackButton: View {
    /// 버튼이 떠나는 범위입니다.
    public enum Kind: Sendable {
        /// 한 화면만 돌아갑니다. 시스템 뒤로 버튼과 같은 SF Symbols 꺾쇠와 굵기입니다.
        case back
        /// 여러 화면에 걸친 흐름 전체를 닫습니다. 시스템 닫기 버튼(`Button(role: .close)`)의 X입니다.
        case close
    }

    private let kind: Kind
    private let accessibilityName: String
    private let action: () -> Void

    /// - Parameter accessibilityName: VoiceOver가 읽는 이름입니다. 문구는 쓰는 도메인이 정합니다.
    public init(_ kind: Kind = .back, accessibilityName: String, action: @escaping () -> Void) {
        self.kind = kind
        self.accessibilityName = accessibilityName
        self.action = action
    }

    public var body: some View {
        switch kind {
        case .back:
            Button(action: action) {
                Image(systemName: "chevron.backward")
                    .fontWeight(.semibold)
            }
            .accessibilityLabel(accessibilityName)
        case .close:
            Button(role: .close, action: action)
                .accessibilityLabel(accessibilityName)
        }
    }
}

/// 시스템 내비게이션 바와 툴바에 두는 글자 버튼입니다. `ToolbarItem` 안에만 둡니다.
///
/// 앱 루트가 내려보내는 글자 스타일(번들 글꼴, 고정 행간, 자간)을 풀어 시스템 막대 글자로 보입니다. 앱 행간이 남으면 큰 글자에서
/// 글자가 시스템 바탕 밖으로 밀립니다. 바탕, 터치 영역, 간격과 큰 글자 처리는 시스템이 줍니다.
public struct ManyakToolbarTextButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let label: String
    private let action: () -> Void

    public init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
        }
        .font(nil)
        .lineHeight(nil)
        .tracking(0)
    }
}
