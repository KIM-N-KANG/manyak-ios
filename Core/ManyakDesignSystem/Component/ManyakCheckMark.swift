import SwiftUI

/// 여러 항목을 각각 켜고 끄는 행 앞의 원형 체크입니다. 켜지면 brand 원 안에 흰 체크, 꺼지면 빈 원입니다.
///
/// iOS에는 사각 체크박스가 없어 미리 알림 앱 같은 원형 체크를 씁니다. 표시만 하므로 VoiceOver에서 숨기고,
/// 쓰는 쪽이 행 전체를 토글로 읽히게 합니다.
public struct ManyakCheckMark: View {
    @Environment(\.manyakTheme) private var theme

    private let isOn: Bool
    private let scaledLike: ManyakTextStyle

    /// - Parameter scaledLike: 체크가 글자 크기 설정을 따라 함께 커질 기준 글자 역할입니다. 옆 문구의 역할을 넘깁니다.
    public init(isOn: Bool, scaledLike: ManyakTextStyle) {
        self.isOn = isOn
        self.scaledLike = scaledLike
    }

    public var body: some View {
        Group {
            if isOn {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(theme.colors.textInverse, theme.colors.brand)
            } else {
                Image(systemName: "circle")
                    .resizable()
                    .foregroundStyle(theme.colors.textSubtlest)
            }
        }
        .manyakIconFrame(theme.sizes.icon, scaledLike: scaledLike)
        .accessibilityHidden(true)
    }
}
