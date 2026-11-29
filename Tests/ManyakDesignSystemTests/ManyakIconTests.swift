import Testing
import UIKit

@testable import ManyakDesignSystem

@Suite("아이콘 Asset Catalog")
struct ManyakIconTests {
    /// 브랜드 가이드나 다색 도안이라 쓰는 쪽 색으로 칠하지 않는 자산
    private let originals: Set<ManyakIcon> = [.logoGoogle, .logoKakao, .logoManyak, .storyOriginalTag, .ifCreditMark]

    @Test("모든 아이콘을 번들에서 읽고 단색 아이콘은 쓰는 쪽 색으로 칠한다")
    func loadsEveryIconWithRenderingMode() throws {
        for icon in ManyakIcon.allCases {
            let image = try #require(UIImage(named: icon.rawValue, in: .module, with: nil), "\(icon)")
            let expected: UIImage.RenderingMode = originals.contains(icon) ? .alwaysOriginal : .alwaysTemplate

            #expect(image.renderingMode == expected, "\(icon)")
        }
    }

    @Test("하단 탭 아이콘은 filled와 outline 쌍으로 있다")
    func tabIconsComeInPairs() {
        for tab in ["home", "chat", "studio", "explore", "my"] {
            #expect(ManyakIcon(rawValue: "ic_nav_\(tab)_filled") != nil)
            #expect(ManyakIcon(rawValue: "ic_nav_\(tab)_outline") != nil)
        }
    }

    @Test("벡터 아이콘은 Android 원본의 dp 크기를 pt 크기로 유지한다")
    func keepsAndroidDimensions() throws {
        let add = try #require(UIImage(named: ManyakIcon.add.rawValue, in: .module, with: nil))
        let logo = try #require(UIImage(named: ManyakIcon.logoManyak.rawValue, in: .module, with: nil))

        #expect(add.size == CGSize(width: 24, height: 24))
        #expect(logo.size == CGSize(width: 89, height: 32))
    }
}
