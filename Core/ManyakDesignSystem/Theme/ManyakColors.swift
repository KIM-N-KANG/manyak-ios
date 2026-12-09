import SwiftUI
import UIKit

/// 팔레트입니다. 화면 코드가 직접 쓰지 못하게 감추고 시맨틱 색만 공개합니다.
private enum Palette {
    static let gray0: UInt32 = 0xFFFFFF
    static let gray50: UInt32 = 0xFCFCFC
    static let gray100: UInt32 = 0xF5F5F5
    static let gray150: UInt32 = 0xEEEEEE
    static let gray250: UInt32 = 0xB9B9B9
    static let gray300: UInt32 = 0x9F9F9F
    static let gray350: UInt32 = 0x969696
    static let gray400: UInt32 = 0x8D8D8D
    static let gray500: UInt32 = 0x7E7E7E
    static let gray550: UInt32 = 0x747474
    static let gray650: UInt32 = 0x666666
    static let gray750: UInt32 = 0x575757
    static let gray800: UInt32 = 0x3A3A3A
    static let gray850: UInt32 = 0x2C2C2C
    static let gray900: UInt32 = 0x1F1F1F
    static let gray950: UInt32 = 0x131313

    static let green50: UInt32 = 0xE8F8EE
    static let green400: UInt32 = 0x58C58F
    static let green600: UInt32 = 0x05A66B
    static let green700: UInt32 = 0x00995F
    static let green800: UInt32 = 0x00804B
    static let green900: UInt32 = 0x006034
    static let green950: UInt32 = 0x00411F

    static let red50: UInt32 = 0xFFECE8
    static let red400: UInt32 = 0xFF7669
    static let red700: UInt32 = 0xE23531
    static let red800: UInt32 = 0xC1191C
    static let red900: UInt32 = 0x95000A
    static let red950: UInt32 = 0x6A0000

    static let amber50: UInt32 = 0xFDF2E2
    static let amber400: UInt32 = 0xE09E32
    static let amber700: UInt32 = 0xB66E00
    static let amber800: UInt32 = 0x9A5700
    static let amber950: UInt32 = 0x512600

    static let blue50: UInt32 = 0xE9F5FF
    static let blue400: UInt32 = 0x6BB1FD
    static let blue700: UInt32 = 0x2F82D6
    static let blue800: UInt32 = 0x186AB7
    static let blue950: UInt32 = 0x003364

    static let black: UInt32 = 0x000000
    static let white: UInt32 = 0xFFFFFF

    // 제공자 로그인 버튼의 브랜드 지침 색입니다.
    static let kakaoYellow: UInt32 = 0xFEE500
    static let googleGray: UInt32 = 0xF2F2F2

    // 표지 위 태그와 뱃지의 바탕 필드 색입니다. ORIGINAL 태그의 웹 도안, Android와 같은 값입니다.
    static let coverBadgeField: UInt32 = 0x111414
}

/// 화면이 쓰는 색입니다. 각 색은 라이트와 다크 값을 함께 가지고 놓인 자리의 모양에 따라 바뀝니다.
///
/// 조합 제약: `textSubtlest`를 `backgroundNeutral` 계열 위에 쓰지 않습니다(4.5:1 미만이라 `textSubtle`을 씀).
/// `textDisabled`는 읽어야 하는 글자에 쓰지 않습니다(3:1 미만).
public struct ManyakColors: Sendable {
    public let brand: Color
    public let text: Color
    public let textSubtle: Color
    public let textSubtlest: Color
    /// 서사의 상황 묘사. 라이트는 `textSubtlest`와 같지만 본문과 함께 읽는 글이라 다크에서 더 밝습니다.
    public let textNarration: Color
    public let textDisabled: Color
    public let textInverse: Color
    public let textBrand: Color
    public let textDanger: Color
    public let textWarning: Color
    public let textInformation: Color
    public let surface: Color
    public let surfaceRaised: Color
    public let backgroundNeutral: Color
    public let backgroundNeutralPressed: Color
    /// 시트처럼 떠 있는 표면 위의 보조 채움. 다크에서 `backgroundNeutral`은 `surfaceRaised`와 같아 묻힙니다.
    public let backgroundNeutralRaised: Color
    /// 밀어서 나오는 중립 동작(알림함 읽음)처럼 흰 글자와 아이콘을 얹는 진한 회색 채움입니다. 라이트와 다크가 같습니다.
    public let backgroundNeutralBold: Color
    /// 회색 상자(`backgroundNeutral`, `backgroundNeutralRaised`) 안 보조 버튼의 채움. 상자보다 한 단계 밝고
    /// `borderInputSubtle` 테두리와 함께 씁니다. 회색 위에 회색을 겹쳐 진해 보이지 않게 합니다.
    public let backgroundOnNeutral: Color
    /// 설정 앱처럼 묶음 목록을 까는 화면의 바탕. 다른 화면과 같은 `surface`입니다.
    public let surfaceGrouped: Color
    /// 묶음 목록의 행 바탕. 이프 충전의 잔액 상자 같은 회색 상자(`backgroundNeutral`)와 같은 색입니다.
    public let surfaceGroupedRow: Color
    /// 세그먼트 컨트롤의 고른 칸. 화면 바탕 위의 시스템 고른 칸과 같아 보이는 불투명 색이라, 상단 막대에 붙어 내용이 뒤로
    /// 지나가도 고른 칸으로 비치지 않습니다.
    public let segmentSelected: Color
    /// 고른 항목 채움처럼 바탕 위에 한 겹 더하는 옅은 색. Android의 눌림 색이며 iOS 눌림은 시스템이 그립니다.
    public let overlayPressed: Color
    public let imageViewerScrim: Color
    /// 표지 아래에 붙는 검은 글 영역. 그림 위라 라이트와 다크가 같습니다.
    public let imageCaption: Color
    public let textOnImage: Color
    public let textOnImageSubtle: Color
    public let backgroundOnImage: Color
    /// 표지 위 밝은 뱃지(공개 범위의 공개)입니다. 그림 위라 라이트와 다크가 같습니다.
    public let backgroundOnImageLight: Color
    /// 밝은 그림 위에서도 흰 글자가 읽히는 어두운 뱃지(화풍 이름)입니다. 그림 위라 라이트와 다크가 같습니다.
    public let backgroundOnImageDark: Color
    /// 표지 위 태그와 뱃지(ORIGINAL, 턴 수, 좋아요 수, 비공개) 뒤에 흐림과 함께 까는 옅은 바탕입니다. 그림 위라 라이트와 다크가 같습니다.
    public let backgroundCoverBadge: Color
    public let textOnImageLight: Color
    public let tourScrim: Color
    /// 기능 카드 아래의 옅은 그림자입니다. 다크에서는 바탕이 어두워 더 진하게 둡니다.
    public let featureCardShadow: Color
    /// 제작 방식 그림에서 회색 판 위로 뜬 앱 시트의 그림자와 가장자리 선, 손가락 표시의 그림자입니다. 웹, Android와 같은
    /// 검은색 투명도입니다.
    public let methodArtShadow: Color
    public let methodArtEdge: Color
    public let methodArtTouchShadow: Color
    public let backgroundBrandBold: Color
    public let backgroundBrandBoldPressed: Color
    public let backgroundBrandSubtle: Color
    public let backgroundDangerBold: Color
    public let backgroundDangerBoldPressed: Color
    public let backgroundDangerSubtle: Color
    public let backgroundWarningSubtle: Color
    public let backgroundInformationSubtle: Color
    public let backgroundDisabled: Color
    public let border: Color
    public let borderStrong: Color
    /// 바탕과 같은 색으로 떠 있는 안내 카드의 경계. 딤 위에서 카드가 묻히는 다크에만 보입니다.
    public let borderOverlay: Color
    public let borderInput: Color
    /// 채팅 입력의 경계와 신고 사유 카드의 구분선처럼 시트와 다크 바탕에서도 보여야 하는 옅은 선입니다. 폼 입력창은 키워드 칩과 같은 `border`입니다.
    public let borderInputSubtle: Color
    /// 고른 칩, 화풍과 프로필 프리셋의 고른 테두리. 칩은 `backgroundBrandSubtle` 채움, `textBrand` 글자와 함께 씁니다.
    public let borderBrand: Color
    public let borderDanger: Color
    public let borderWarning: Color
    public let borderInformation: Color
    public let borderFocused: Color
    public let progressIndicator: Color
    /// 카카오 로그인 버튼의 바탕과 글자. 제공자 지침이라 라이트와 다크가 같습니다.
    public let kakaoContainer: Color
    public let kakaoContent: Color
    /// Google 로그인 버튼의 바탕과 글자. 제공자 지침이라 라이트와 다크가 같습니다.
    public let googleContainer: Color
    public let googleContent: Color
    /// Apple 로그인 버튼의 흰 바탕과 검은 로고와 글자. Apple 지침은 흑백 조합만 허용하고 어두운 로그인 화면이라 흰 바탕입니다.
    public let appleContainer: Color
    public let appleContent: Color
}

extension ManyakColors {
    static let standard = ManyakColors(
        brand: .token(Palette.green600, Palette.green600),
        text: .token(Palette.gray950, Palette.gray50),
        textSubtle: .token(Palette.gray750, Palette.gray250),
        textSubtlest: .token(Palette.gray550, Palette.gray400),
        textNarration: .token(Palette.gray550, Palette.gray250),
        textDisabled: .token(Palette.gray350, Palette.gray500),
        textInverse: .token(Palette.gray0, Palette.gray0),
        textBrand: .token(Palette.green800, Palette.green400),
        textDanger: .token(Palette.red800, Palette.red400),
        textWarning: .token(Palette.amber800, Palette.amber400),
        textInformation: .token(Palette.blue800, Palette.blue400),
        surface: .token(Palette.gray50, Palette.gray950),
        surfaceRaised: .token(Palette.gray0, Palette.gray900),
        backgroundNeutral: .token(Palette.gray100, Palette.gray900),
        backgroundNeutralPressed: .token(Palette.gray150, Palette.gray750),
        backgroundNeutralRaised: .token(Palette.gray100, Palette.gray850),
        backgroundNeutralBold: .token(Palette.gray750, Palette.gray750),
        backgroundOnNeutral: .token(Palette.gray0, Palette.gray800),
        surfaceGrouped: .token(Palette.gray50, Palette.gray950),
        surfaceGroupedRow: .token(Palette.gray100, Palette.gray900),
        segmentSelected: .token(Palette.gray0, Palette.gray650),
        // 라이트는 순백 위에서 gray100 근처가 되는 검정 6%, 다크는 한 단계 밝아지는 정도가 비슷한 흰색 8%
        overlayPressed: .token(Palette.black, Palette.white, lightAlpha: 0x0F / 255, darkAlpha: 0x14 / 255),
        imageViewerScrim: .token(Palette.black, Palette.black, lightAlpha: 0.92, darkAlpha: 0.92),
        imageCaption: .token(Palette.black, Palette.black),
        textOnImage: .token(Palette.white, Palette.white),
        textOnImageSubtle: .token(Palette.white, Palette.white, lightAlpha: 0.8, darkAlpha: 0.8),
        backgroundOnImage: .token(Palette.white, Palette.white, lightAlpha: 0.15, darkAlpha: 0.15),
        backgroundOnImageLight: .token(Palette.white, Palette.white, lightAlpha: 0.9, darkAlpha: 0.9),
        backgroundOnImageDark: .token(Palette.black, Palette.black, lightAlpha: 0.5, darkAlpha: 0.5),
        backgroundCoverBadge: .token(
            Palette.coverBadgeField,
            Palette.coverBadgeField,
            lightAlpha: 0.2,
            darkAlpha: 0.2
        ),
        textOnImageLight: .token(Palette.black, Palette.black),
        tourScrim: .token(Palette.black, Palette.black, lightAlpha: 0.5, darkAlpha: 0.5),
        featureCardShadow: .token(Palette.black, Palette.black, lightAlpha: 0.12, darkAlpha: 0.3),
        methodArtShadow: .token(Palette.black, Palette.black, lightAlpha: 0.08, darkAlpha: 0.08),
        methodArtEdge: .token(Palette.black, Palette.black, lightAlpha: 0.04, darkAlpha: 0.04),
        methodArtTouchShadow: .token(Palette.black, Palette.black, lightAlpha: 0.12, darkAlpha: 0.12),
        backgroundBrandBold: .token(Palette.green800, Palette.green800),
        backgroundBrandBoldPressed: .token(Palette.green900, Palette.green900),
        backgroundBrandSubtle: .token(Palette.green50, Palette.green950),
        backgroundDangerBold: .token(Palette.red800, Palette.red800),
        backgroundDangerBoldPressed: .token(Palette.red900, Palette.red900),
        backgroundDangerSubtle: .token(Palette.red50, Palette.red950),
        backgroundWarningSubtle: .token(Palette.amber50, Palette.amber950),
        backgroundInformationSubtle: .token(Palette.blue50, Palette.blue950),
        backgroundDisabled: .token(Palette.gray150, Palette.gray800),
        border: .token(Palette.gray150, Palette.gray850),
        borderStrong: .token(Palette.gray250, Palette.gray800),
        borderOverlay: .token(Palette.black, Palette.gray850, lightAlpha: 0),
        borderInput: .token(Palette.gray400, Palette.gray650),
        borderInputSubtle: .token(Palette.black, Palette.white, lightAlpha: 0.1, darkAlpha: 0.14),
        borderBrand: .token(Palette.green700, Palette.green400),
        borderDanger: .token(Palette.red700, Palette.red400),
        borderWarning: .token(Palette.amber700, Palette.amber400),
        borderInformation: .token(Palette.blue700, Palette.blue400),
        borderFocused: .token(Palette.green700, Palette.green400),
        progressIndicator: .token(Palette.gray400, Palette.gray400),
        kakaoContainer: .token(Palette.kakaoYellow, Palette.kakaoYellow),
        kakaoContent: .token(Palette.black, Palette.black, lightAlpha: 0xE6 / 255, darkAlpha: 0xE6 / 255),
        googleContainer: .token(Palette.googleGray, Palette.googleGray),
        googleContent: .token(Palette.gray900, Palette.gray900),
        appleContainer: .token(Palette.white, Palette.white),
        appleContent: .token(Palette.black, Palette.black)
    )
}

extension Color {
    /// 놓인 자리의 라이트, 다크 모양에 따라 두 값 중 하나로 그려지는 색입니다.
    fileprivate static func token(
        _ light: UInt32,
        _ dark: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> Color {
        let lightColor = UIColor(rgb: light, alpha: lightAlpha)
        let darkColor = UIColor(rgb: dark, alpha: darkAlpha)
        return Color(
            uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark ? darkColor : lightColor
            }
        )
    }
}

extension UIColor {
    fileprivate convenience init(rgb: UInt32, alpha: CGFloat) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}
