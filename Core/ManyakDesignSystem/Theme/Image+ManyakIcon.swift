import SwiftUI

extension Image {
    /// 디자인 시스템 Asset Catalog의 아이콘입니다. 단색 아이콘은 쓰는 쪽의 글자 색으로 칠해집니다.
    /// VoiceOver가 에셋 이름을 읽지 않도록 장식으로 둡니다. 이름이 필요한 자리는 쓰는 쪽이 붙입니다.
    public init(_ icon: ManyakIcon) {
        self.init(decorative: icon.rawValue, bundle: .module)
    }
}

extension View {
    /// 아이콘을 한 변 `side`인 정사각형에 놓고, 글자 크기 설정을 따라 `textStyle`과 같은 비율로 키웁니다.
    ///
    /// SF Symbols가 옆 글자의 글꼴을 따라 커지는 것과 같게 하려고 옆에 놓인 글자의 역할을 넘깁니다. 옆에 글자가 없으면
    /// 아이콘이 속한 행이나 버튼의 주 글자를 넘깁니다. 자리가 좁아 상한이 필요하면 감싼 뷰에 `dynamicTypeSize(_:)`로
    /// 범위를 줍니다. 그러면 글자와 아이콘이 같은 단계에서 멈춥니다. 아이콘을 감싼 틀처럼 함께 자라야 하는 길이는
    /// `ManyakTextStyle.scaled(_:for:)`로 같은 비율을 얻습니다.
    public func manyakIconFrame(_ side: CGFloat, scaledLike textStyle: ManyakTextStyle) -> some View {
        modifier(ScaledIconFrame(side: side, textStyle: textStyle))
    }
}

private struct ScaledIconFrame: ViewModifier {
    let side: CGFloat
    let textStyle: ManyakTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let scaled = textStyle.scaled(side, for: dynamicTypeSize)
        content.frame(width: scaled, height: scaled)
    }
}
