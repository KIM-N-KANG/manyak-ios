import SwiftUI

extension View {
    /// 헤더 바로 아래에 고정하는 줄(세그먼트, 단계 표시)입니다.
    ///
    /// 시스템 상단 막대(`safeAreaBar`)라 스크롤한 내용이 헤더와 이 줄 뒤에서 옅게 사라집니다. 스크롤 영역이나 그것을 담은 뷰에
    /// 붙입니다. 줄 안 뷰에 바탕을 칠하면 그 뒤 내용의 페이드가 가려집니다. 줄이 비면 막대 높이도 0입니다.
    public func manyakTopBar(@ViewBuilder _ bar: () -> some View) -> some View {
        safeAreaBar(edge: .top, spacing: 0) {
            VStack(spacing: 0, content: bar)
        }
    }
}
