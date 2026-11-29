import SwiftUI

extension Image {
    /// 디자인 시스템 Asset Catalog의 아이콘입니다. 단색 아이콘은 쓰는 쪽의 글자 색으로 칠해집니다.
    public init(_ icon: ManyakIcon) {
        self.init(icon.rawValue, bundle: .module)
    }
}
