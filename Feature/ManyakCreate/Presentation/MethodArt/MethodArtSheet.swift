import ManyakDesignSystem
import SwiftUI
import UIKit

/// 그림 안쪽 크기 단위 하나입니다. 웹처럼 폭의 1%를 쓰되 카드가 4:3보다 납작해지면 높이 기준으로 바꿔 장면 전체를
/// 같은 비율로 줄입니다. 글자도 이 단위를 따라 기기 글자 크기 설정과 무관하게 장면에 맞춥니다.
struct ArtScale {
    let unit: CGFloat

    func callAsFunction(_ times: CGFloat) -> CGFloat { unit * times }

    /// 웹 줄 상자처럼 행간 여유를 첫 줄 위와 마지막 줄 아래에도 남기고 위아래로 똑같이 나눕니다.
    func text(
        _ face: ManyakFontFace,
        size: CGFloat,
        lineHeight: CGFloat = 1.5,
        letterSpacing: CGFloat = 0
    ) -> ArtTextStyle {
        let points = unit * size
        let natural = UIFont(name: face.rawValue, size: points)?.lineHeight ?? points * 1.2
        return ArtTextStyle(
            font: .custom(face.rawValue, fixedSize: points),
            tracking: points * letterSpacing,
            leading: max(points * lineHeight - natural, 0),
            space: (" " as NSString).size(withAttributes: [.font: UIFont(name: face.rawValue, size: points) as Any])
                .width
        )
    }
}

struct ArtTextStyle {
    let font: Font
    let tracking: CGFloat
    /// 한 줄 높이에서 글꼴 자체 높이를 뺀 여유입니다.
    let leading: CGFloat
    /// 띄어쓰기 한 칸의 폭입니다.
    let space: CGFloat
}

extension View {
    func artText(_ style: ArtTextStyle) -> some View {
        font(style.font)
            .tracking(style.tracking)
            .lineSpacing(style.leading)
            .padding(.vertical, style.leading / 2)
    }
}

/// 회색 판 위로 앱 화면 시트가 아래로 흘러나가는 구도입니다. 시트는 위에서 7u 내려와 아래 끝을 4u 넘겨 잘립니다.
/// 장식이라 접근성 트리에서 뺍니다.
///
/// 화면에 있는 동안 한 바퀴를 끝없이 돌고, 동작 줄이기에서는 마지막 장면에 멈춥니다. 다시 보이면 처음부터 돕니다.
struct MethodArtSheet<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private let loopMillis: Double
    private let stillMillis: Double
    private let startDelay: Double
    private let content: (ArtScale, Double) -> Content

    init(
        loopMillis: Double,
        stillMillis: Double,
        startDelay: Double = 0,
        @ViewBuilder content: @escaping (ArtScale, Double) -> Content
    ) {
        self.loopMillis = loopMillis
        self.stillMillis = stillMillis
        self.startDelay = startDelay
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let art = ArtScale(unit: min(proxy.size.width, proxy.size.height * 4 / 3) / 100)
            let shape = UnevenRoundedRectangle(topLeadingRadius: art(4), topTrailingRadius: art(4))
            ZStack(alignment: .top) {
                theme.colors.backgroundNeutral
                TimelineView(.animation(paused: reduceMotion)) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(start) * 1000 - startDelay
                    let time = reduceMotion ? stillMillis : max(elapsed, 0).truncatingRemainder(dividingBy: loopMillis)
                    content(art, time)
                        .frame(width: art(84), height: proxy.size.height - art(7) + art(4), alignment: .topLeading)
                        .background(theme.colors.surface, in: shape)
                        .background {
                            shape
                                .stroke(theme.colors.methodArtEdge, lineWidth: art(0.6))
                                .shadow(color: theme.colors.methodArtShadow, radius: art(4), y: art(3))
                        }
                }
                .padding(.top, art(7))
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .clipped()
        .accessibilityHidden(true)
        .onAppear { start = Date() }
    }
}

/// 키워드 칩입니다. 선택되면 채움과 테두리, 글자가 함께 브랜드 색으로 바뀝니다.
struct ArtChip: View {
    @Environment(\.manyakTheme) private var theme
    let art: ArtScale
    let label: String
    let on: Double

    var body: some View {
        Text(label)
            .artText(art.text(.pretendardMedium, size: 3.6))
            .foregroundStyle(theme.colors.text.mix(with: theme.colors.textBrand, by: on))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, art(3))
            .padding(.vertical, art(1.9))
            .background {
                ArtControl(
                    art: art,
                    fill: theme.colors.surfaceRaised.mix(with: theme.colors.backgroundBrandSubtle, by: on),
                    ring: theme.colors.border.mix(with: theme.colors.borderBrand, by: on)
                )
            }
    }
}

/// 칩과 입력 칸의 채움과 안쪽 테두리입니다. 웹은 inset box-shadow로 그립니다.
struct ArtControl: View {
    let art: ArtScale
    let fill: Color
    let ring: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: art(3.6))
        shape.fill(fill).overlay { shape.strokeBorder(ring, lineWidth: art(0.35)) }
    }
}

/// 손가락 터치 표시입니다. 가운데가 `center`에 놓입니다.
struct ArtTouch: View {
    @Environment(\.manyakTheme) private var theme
    let art: ArtScale
    let center: CGPoint
    let alpha: Double
    let scale: Double

    var body: some View {
        // 테두리는 원 바깥쪽에 두릅니다.
        ZStack {
            Circle().fill(theme.colors.text.opacity(0.16))
            Circle().stroke(theme.colors.surface.opacity(0.7), lineWidth: art(0.5)).padding(-art(0.5) / 2)
        }
        .frame(width: art(7), height: art(7))
        .shadow(color: theme.colors.methodArtTouchShadow, radius: art(1.5), y: art(1))
        .scaleEffect(scale)
        .opacity(alpha)
        .position(center)
        .allowsHitTesting(false)
    }
}
