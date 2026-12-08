import CoreGraphics
import SwiftUI
import Testing

@testable import ManyakDesignSystem

@Suite("사업자 정보 푸터")
struct ManyakBusinessInfoFooterTests {
    @Test("여덟 쌍을 웹 사이트 상수와 같은 순서와 값으로 둔다")
    func pairsMatchWebConstants() {
        let pairs = BusinessInfo.pairs.map { [$0.label, $0.value] }
        #expect(
            pairs == [
                ["상호", "나그네랩"],
                ["대표", "강경현"],
                ["사업자등록번호", "202-04-55303"],
                ["통신판매업 신고번호", "2026-용인기흥-01998"],
                ["주소", "경기도 용인시 기흥구 구갈로60번길 9-1, 7층 7053호(구갈동, 라파빌딩)"],
                ["전화", "0507-1356-6089"],
                ["이메일", "contact@manyak.app"],
                ["호스팅서비스 제공자", "Vercel Inc., Oracle Corporation"],
            ]
        )
    }

    @Test("공정위 주소는 표시하는 사업자등록번호의 숫자로 만든다")
    func ftcURLUsesRegistrationDigits() {
        #expect(BusinessInfo.ftcURL?.absoluteString == "https://www.ftc.go.kr/bizCommPop.do?wrkr_no=2020455303")
    }

    private func fixed(_ width: CGFloat, _ height: CGFloat = 20) -> (ProposedViewSize) -> CGSize {
        { _ in CGSize(width: width, height: height) }
    }

    private let links = FooterFlowLayout(
        horizontalSpacing: 8,
        verticalSpacing: 8,
        separator: CGSize(width: 1, height: 12)
    )

    @Test("한 줄에 들어가면 세 링크 사이에 세로선 두 개를 그린다")
    func linksOnOneLine() {
        let placements = links.arrange([fixed(80), fixed(0), fixed(80), fixed(0), fixed(80)], width: 400)
        #expect(placements.allSatisfy { !$0.isHidden })
        #expect(placements.map(\.frame.minX) == [0, 88, 97, 185, 194])
        #expect(placements[1].frame.size == CGSize(width: 1, height: 12))
        // 세로선은 링크 줄의 가운데에 둡니다.
        #expect(placements[1].frame.minY == 4)
    }

    @Test("좁으면 넘친 링크를 다음 줄 맨 앞에 두고 줄 끝의 세로선은 그리지 않는다")
    func wrappedLinkDropsSeparator() {
        let placements = links.arrange([fixed(80), fixed(0), fixed(80), fixed(0), fixed(80)], width: 200)
        #expect(!placements[1].isHidden)
        #expect(placements[3].isHidden)
        #expect(placements[4].frame.origin == CGPoint(x: 0, y: 28))
    }

    @Test("줄보다 넓은 쌍은 줄 폭으로 접고 다음 쌍은 새 줄에서 시작한다")
    func widePairFoldsToLineWidth() {
        let pairs = FooterFlowLayout(horizontalSpacing: 12, verticalSpacing: 4)
        let wide: (ProposedViewSize) -> CGSize = { proposal in
            guard let width = proposal.width else { return CGSize(width: 500, height: 16) }
            return CGSize(width: width, height: 32)
        }
        let placements = pairs.arrange([fixed(60, 16), wide, fixed(60, 16)], width: 300)
        #expect(placements[0].frame.origin == .zero)
        #expect(placements[1].frame == CGRect(x: 0, y: 20, width: 300, height: 32))
        #expect(placements[2].frame.origin == CGPoint(x: 0, y: 56))
    }

    @Test("배치에 넘기는 크기는 무한, NaN과 음수를 0으로 바꾼다")
    func placeableClampsInvalidSizes() {
        #expect(FooterFlowLayout.placeable(CGSize(width: CGFloat.infinity, height: 12)) == CGSize(width: 0, height: 12))
        #expect(FooterFlowLayout.placeable(CGSize(width: 10, height: CGFloat.nan)) == CGSize(width: 10, height: 0))
        #expect(FooterFlowLayout.placeable(CGSize(width: -4, height: -CGFloat.infinity)) == .zero)
    }
}
