import SwiftUI

extension Image {
    /// 디자인 시스템 Asset Catalog의 아이콘입니다. 단색 아이콘은 쓰는 쪽의 글자 색으로 칠해집니다.
    /// VoiceOver가 에셋 이름을 읽지 않도록 장식으로 둡니다. 이름이 필요한 자리는 쓰는 쪽이 붙입니다.
    public init(_ icon: ManyakIcon) {
        self.init(decorative: icon.rawValue, bundle: .module)
    }
}
