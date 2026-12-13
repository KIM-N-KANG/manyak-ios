import SwiftUI

/// 여백입니다. 이름은 크기가 아니라 쓰이는 상황으로 붙입니다.
public struct ManyakSpacing: Sendable {
    /// 2pt. 아이콘과 라벨 사이
    public let hairline: CGFloat
    /// 4pt. 인접한 인라인 요소
    public let inline: CGFloat
    /// 6pt. 촘촘한 요소 사이
    public let dense: CGFloat
    /// 8pt. 목록 항목 간격과 버튼 안쪽 세로
    public let compact: CGFloat
    /// 10pt. 입력, 칩, 메뉴 항목의 세로 안쪽
    public let controlVertical: CGFloat
    /// 12pt. 컴포넌트 안쪽 기본
    public let component: CGFloat
    /// 14pt. 입력, 칩, 메뉴 항목의 가로 안쪽
    public let controlHorizontal: CGFloat
    /// 16pt. 키보드가 올라와 폼 입력 칸을 스크롤해 보일 때 칸 위아래에 남기는 여백
    public let inputReveal: CGFloat
    /// 16pt. 화면 좌우 여백
    public let gutter: CGFloat
    /// 20pt. 시트 내용의 좌우 여백. 시트 위 모서리가 둥글게 크게 깎여 왼쪽 위 제목이 화면 여백 16pt로는 모서리에 붙어 보입니다.
    public let sheetGutter: CGFloat
    /// 20pt. 읽는 본문 블록의 세로 여백과 블록 안 조각 사이
    public let passage: CGFloat
    /// 20pt. 시스템 묶음 목록(insetGrouped) 행 상자의 좌우 안쪽 여백. 묶음 목록 밖에서 같은 행 상자를 그릴 때 내용을
    /// 마이 메뉴 행과 같은 자리에 둡니다.
    public let groupedRowInset: CGFloat
    /// 24pt. 섹션 사이
    public let section: CGFloat
    /// 32pt. 큰 구획 사이
    public let block: CGFloat
    /// 64pt. 화면 상단 첫 요소 위 여유
    public let screenTop: CGFloat
    /// 32pt. 스크롤 영역 하단 여유
    public let screenBottom: CGFloat

    static let standard = ManyakSpacing(
        hairline: 2,
        inline: 4,
        dense: 6,
        compact: 8,
        controlVertical: 10,
        component: 12,
        controlHorizontal: 14,
        inputReveal: 16,
        gutter: 16,
        sheetGutter: 20,
        passage: 20,
        groupedRowInset: 20,
        section: 24,
        block: 32,
        screenTop: 64,
        screenBottom: 32
    )
}

/// 모서리 모양입니다. `pill`은 큰 반지름이 아니라 캡슐이라 값 대신 모양으로 둡니다.
public struct ManyakShapes: Sendable {
    /// 12pt. 셀렉트 메뉴 항목과 콘텐츠 안 작은 글자 버튼
    public let menuItem: RoundedRectangle
    /// 14pt. 작은 썸네일과 작은 아이콘 컨테이너
    public let thumbnail: RoundedRectangle
    /// 18pt. 셀렉트 칸, 입력창, 탭과 앱이 그리는 버튼
    public let control: RoundedRectangle
    /// 34pt. 제작 안내 대화창. 시스템 알림창과 같은 곡률입니다
    public let dialog: RoundedRectangle
    /// 22pt. 카드, 목록 항목, 목록 카드의 표지
    public let card: RoundedRectangle
    /// 26pt. 앱이 그리는 떠 있는 판
    public let overlay: RoundedRectangle
    /// 26pt. 묶음 목록 밖에서 묶음 행 바탕(`surfaceGroupedRow`)을 까는 상자. 시스템 묶음 목록(insetGrouped)의 행 상자와
    /// 같은 모서리라 마이 탭의 묶음과 나란히 보아도 같은 상자로 읽힙니다.
    public let groupedRow: RoundedRectangle
    /// 22pt. 여러 줄 입력창. 한 줄 입력창은 `pill`(캡슐)이고 여러 줄은 캡슐이 될 수 없어 큰 둥근 사각형으로 둡니다.
    public let textArea: RoundedRectangle
    /// 30pt. 화면의 주인공으로 크게 놓이는 카드
    public let featureCard: RoundedRectangle
    /// 배지, 칩, 아바타
    public let pill: Capsule

    static let standard = ManyakShapes(
        menuItem: RoundedRectangle(cornerRadius: 12),
        thumbnail: RoundedRectangle(cornerRadius: 14),
        control: RoundedRectangle(cornerRadius: 18),
        dialog: RoundedRectangle(cornerRadius: 34),
        card: RoundedRectangle(cornerRadius: 22),
        overlay: RoundedRectangle(cornerRadius: 26),
        groupedRow: RoundedRectangle(cornerRadius: 26),
        textArea: RoundedRectangle(cornerRadius: 22),
        featureCard: RoundedRectangle(cornerRadius: 30),
        pill: Capsule()
    )
}

/// 조작 요소와 아이콘의 보이는 크기입니다. 터치 영역은 `minimumTouchTarget` 이상으로 따로 넓힙니다.
public struct ManyakSizes: Sendable {
    /// 44pt. 모든 조작 요소의 최소 터치 영역
    public let minimumTouchTarget: CGFloat
    /// 48pt. 버튼, 탭, 메뉴 행처럼 일반 조작의 높이
    public let control: CGFloat
    /// 40pt. 입력창, 칩, 셀렉트 앵커처럼 밀도 높은 조작의 최소 높이
    public let input: CGFloat
    /// 40pt. 카드 안에 놓이는 라벨 버튼의 보이는 높이
    public let controlCompact: CGFloat
    /// 36pt. 회색 상자 안 캡슐 버튼(`ManyakInsetButton`, 잔액 카드의 내역과 충전)의 보이는 높이
    public let controlInset: CGFloat
    /// 32pt. 작은 보조 버튼
    public let controlSmall: CGFloat
    /// 40pt. 화면 안 탭으로 쓰는 세그먼트 컨트롤의 높이. 시스템 기본(32pt)보다 조금 높여 입력창과 맞춥니다.
    public let segmentedControl: CGFloat
    /// 28pt. 제목 줄 높이 안에 드는 원형 보조 버튼
    public let controlTiny: CGFloat
    /// 12pt. 작은 보조 버튼 안 12pt 라벨 옆 아이콘
    public let iconTiny: CGFloat
    /// 16pt. 밀도 높은 조작 안 라벨 옆 아이콘
    public let iconSmall: CGFloat
    /// 20pt. 라벨 옆 아이콘과 제공자 로고
    public let icon: CGFloat
    /// 24pt. 하단 탭 아이콘
    public let tabIcon: CGFloat
    /// 24pt. 시스템 내비게이션 바와 툴바 안 아이콘. 바탕과 터치 영역은 시스템이 줍니다.
    public let toolbarIcon: CGFloat
    /// 24pt. 로고 락업의 높이. 폭은 원본 비율 89:32를 따릅니다.
    public let logo: CGFloat
    /// 64pt. 시작 화면의 로고 심벌
    public let startupSymbol: CGFloat
    /// 156pt. 스플래시 마스코트를 그리는 64단위 viewport의 한 변입니다. 보이는 몸 폭은 116pt로 402pt 폭 화면의 29%입니다.
    /// 모든 기기에서 같은 점 크기라 실행 화면에 같은 크기의 정지 그림을 두는 방식으로 바꿔도 첫 프레임과 맞습니다.
    public let splashMascot: CGFloat
    /// 32pt. 표지나 그림이 없는 자리 가운데의 로고 심벌
    public let placeholderSymbol: CGFloat
    /// 2pt. 선택하지 않은 체크박스 경계
    public let selectionBorderWidth: CGFloat
    /// 60pt. 텍스트 시머 띠의 반폭
    public let shimmerBandHalfWidth: CGFloat
    /// 10pt. 마스코트 무대 바탕 점의 간격
    public let generationDotGap: CGFloat
    /// 1pt. 마스코트 무대 바탕 점의 반지름
    public let generationDotRadius: CGFloat
    /// 4pt. 제작 대기 문구 앞 점의 지름
    public let phraseDot: CGFloat
    /// 3pt. 제작 대기 문구 앞 점이 떠오르는 높이
    public let phraseDotLift: CGFloat
    /// 8pt. 제작 대기 문구 글자와 지연 힌트가 떠오르는 거리
    public let phraseRise: CGFloat
    /// 288pt. 채팅 안내 투어 카드의 폭
    public let tourCardWidth: CGFloat
    /// 256pt. 버튼에 붙어 뜨는 작은 안내 팝오버의 폭
    public let popoverWidth: CGFloat
    /// 6pt. 채팅 안내 투어 카드의 단계 점 지름
    public let tourStepDot: CGFloat
    /// 48pt. 간편 제작 첫 안내에서 마스코트 프로필의 지름
    public let mascotAvatar: CGFloat
    /// 128pt. 제작 탭의 스토리, 초안, 검수 제출본 표지 폭
    public let studioCoverWidth: CGFloat
    /// 56pt. 채팅 목록 카드의 표지 폭
    public let chatListCoverWidth: CGFloat
    /// 제작 방식 카드의 높이 범위입니다. 667pt와 924pt 화면에서 두 카드가 나눠 갖는 높이입니다.
    public let createMethodCardMinHeight: CGFloat
    public let createMethodCardMaxHeight: CGFloat
    /// 키워드 칩 골격의 칸 폭입니다.
    public let keywordSkeletonChipWidths: [CGFloat]
    /// 8pt. 헤더 공지 버튼 아이콘 위의 안 읽음 점
    public let unreadDot: CGFloat
    /// 6pt. 목록 제목 끝의 안 읽음 점
    public let unreadDotInline: CGFloat
    /// 240pt. 장르 검색 메뉴의 최대 높이
    public let menuMaxHeight: CGFloat
    /// 284pt. 시트 안에서 펼치는 선택 목록의 최대 높이
    public let choiceListMaxHeight: CGFloat
    /// 0.3. 채팅 입력 영역의 칸 목록과 입력칸이 키보드 위에 남은 채팅방 높이에서 차지할 수 있는 최대 비율. 넘으면 입력 상자 안에서 스크롤
    public let chatComposerMaxHeightRatio: CGFloat
    /// 0.4. 채팅 입력 수정 중 고치는 턴의 응답, 뒤 턴과 추천 영역의 불투명도
    public let chatEditingDimmedOpacity: CGFloat
    /// 0.8. 채팅방 헤더와 입력 영역 뒤 가장자리에 덧까는 화면 바탕색의 불투명도
    public let chatEdgeVeilOpacity: CGFloat
    /// 1pt. 카드, 버튼, 칩, 이미지 테두리와 구분선
    public let borderWidth: CGFloat
    /// 1pt. 입력과 검색 메뉴의 경계
    public let inputBorderWidth: CGFloat
    /// 1.5pt. 밑줄 탭의 선택 표시선
    public let underlineTabIndicator: CGFloat
    /// 3pt. 로그인 가입 혜택 배지가 떠오르는 높이
    public let floatingBadgeLift: CGFloat
    /// 6pt. 그림 위 제목이 읽히도록 글자 둘레를 화면 바탕색으로 흐리게 감싸는 반경
    public let headlineShadowRadius: CGFloat
    /// 56pt. 마이 프로필 머리글의 원형 이미지
    public let profileAvatar: CGFloat
    /// 24pt. 마이의 연동 계정 칩과 연동 버튼 높이
    public let accountChip: CGFloat
    /// 3pt. 미연동 버튼 점선의 대시와 간격
    public let accountChipDash: CGFloat
    /// 48pt. 홈과 마이 하단 사업자 정보 푸터가 위 내용 끝에서 구분선까지 두는 거리
    public let businessInfoFooterTopGap: CGFloat
    /// 12pt. 푸터 문서 링크 사이 세로선 높이
    public let businessInfoLinkSeparatorHeight: CGFloat
    /// 96pt. 프로필 수정의 원형 이미지
    public let profileEditImage: CGFloat
    /// 32pt. 프로필 수정 이미지의 연필 배지
    public let profileEditBadge: CGFloat
    /// 2pt. 연필 배지를 이미지와 떼어 보이는 경계
    public let profileEditBadgeBorder: CGFloat
    /// 0.7. 프로필 프리셋 시트에서 격자가 화면 높이에서 차지할 수 있는 최대 비율
    public let presetGridMaxHeightRatio: CGFloat
    /// 스토리 뱃지(장르, 턴 수)의 최소 높이입니다. 탐색 타일, 목록 카드, 상세 순서입니다.
    public let storyBadgeTiny: CGFloat
    public let storyBadgeCompact: CGFloat
    public let storyBadgeLarge: CGFloat
    /// 탐색 타일 왼쪽 위 ORIGINAL 태그 그림의 폭입니다. 태그는 왼쪽 여백만큼 더 넓습니다.
    public let exploreOriginalTagWidth: CGFloat
    /// 홈 카드 표지 왼쪽 위 ORIGINAL 태그 그림의 폭입니다. 태그는 왼쪽 여백만큼 더 넓습니다.
    public let homeOriginalTagWidth: CGFloat
    /// 6pt. ORIGINAL 태그 바탕의 오른쪽 아래 곡률입니다. 웹 도안, Android와 같은 값입니다.
    public let originalTagCornerRadius: CGFloat
    /// 지울 수 있는 칩의 x 아이콘과 최근 검색어 칩 글자의 최대 폭입니다.
    public let chipCloseIcon: CGFloat
    public let recentSearchChipTextMaxWidth: CGFloat
    /// 목록 카드 표지 뱃지의 아이콘입니다. 상세 표지는 iconSmall입니다.
    public let coverBadgeIconCompact: CGFloat
    /// 가로 스크롤 줄의 남은 쪽 가장자리를 투명하게 지우는 폭입니다.
    public let edgeFadeWidth: CGFloat
    /// 가입 온보딩 캐러셀입니다. 가운데 카드는 화면 폭의 비율과 최대 폭 중 작은 쪽이고 옆 카드는 이만큼 줄고 흐려집니다.
    public let onboardingCardWidthRatio: CGFloat
    public let onboardingCardMaxWidth: CGFloat
    /// 큰 글자로 남은 높이가 줄어도 카드가 이 폭 비율 밑으로 줄지 않게 화면을 세로로 스크롤합니다.
    public let onboardingCardMinWidthRatio: CGFloat
    public let onboardingSideCardScale: CGFloat
    public let onboardingSideCardOpacity: CGFloat
    /// 쓸 수 있는 높이가 이보다 낮으면 캐러셀 높이를 고정하고 화면을 세로로 스크롤합니다.
    public let onboardingCompactScreenHeight: CGFloat
    public let onboardingCompactCarouselHeight: CGFloat
    /// 흰 글 영역이 같은 밝기의 바탕에 묻히지 않게 기능 카드 아래만 살짝 가라앉히는 그림자입니다.
    public let featureCardShadowRadius: CGFloat
    public let featureCardShadowOffset: CGFloat

    static let standard = ManyakSizes(
        minimumTouchTarget: 44,
        control: 48,
        input: 40,
        controlCompact: 40,
        controlInset: 36,
        controlSmall: 32,
        segmentedControl: 40,
        controlTiny: 28,
        iconTiny: 12,
        iconSmall: 16,
        icon: 20,
        tabIcon: 24,
        toolbarIcon: 24,
        logo: 24,
        startupSymbol: 64,
        splashMascot: 156,
        placeholderSymbol: 32,
        selectionBorderWidth: 2,
        shimmerBandHalfWidth: 60,
        generationDotGap: 10,
        generationDotRadius: 1,
        phraseDot: 4,
        phraseDotLift: 3,
        phraseRise: 8,
        tourCardWidth: 288,
        popoverWidth: 256,
        tourStepDot: 6,
        mascotAvatar: 48,
        studioCoverWidth: 128,
        chatListCoverWidth: 56,
        createMethodCardMinHeight: 289.5,
        createMethodCardMaxHeight: 402,
        keywordSkeletonChipWidths: [64, 80, 56, 72, 64, 88, 56, 72],
        unreadDot: 8,
        unreadDotInline: 6,
        menuMaxHeight: 240,
        choiceListMaxHeight: 284,
        chatComposerMaxHeightRatio: 0.3,
        chatEditingDimmedOpacity: 0.4,
        chatEdgeVeilOpacity: 0.8,
        borderWidth: 1,
        inputBorderWidth: 1,
        underlineTabIndicator: 1.5,
        floatingBadgeLift: 3,
        headlineShadowRadius: 6,
        profileAvatar: 56,
        accountChip: 24,
        accountChipDash: 3,
        businessInfoFooterTopGap: 48,
        businessInfoLinkSeparatorHeight: 12,
        profileEditImage: 96,
        profileEditBadge: 32,
        profileEditBadgeBorder: 2,
        presetGridMaxHeightRatio: 0.7,
        storyBadgeTiny: 18,
        storyBadgeCompact: 20,
        storyBadgeLarge: 28,
        exploreOriginalTagWidth: 72,
        homeOriginalTagWidth: 78,
        originalTagCornerRadius: 6,
        chipCloseIcon: 14,
        recentSearchChipTextMaxWidth: 192,
        coverBadgeIconCompact: 14,
        edgeFadeWidth: 40,
        onboardingCardWidthRatio: 0.76,
        onboardingCardMaxWidth: 360,
        onboardingCardMinWidthRatio: 0.5,
        onboardingSideCardScale: 0.88,
        onboardingSideCardOpacity: 0.4,
        onboardingCompactScreenHeight: 600,
        onboardingCompactCarouselHeight: 420,
        featureCardShadowRadius: 16,
        featureCardShadowOffset: 8
    )
}

/// 화면 안 요소의 전환 시간(밀리초)입니다. 화면 전환과 탭 전환은 시스템 기본을 따라 토큰이 없습니다.
public struct ManyakMotion: Sendable {
    /// 작은 요소가 나타날 때
    public let elementEnterMillis: Int
    /// 작은 요소가 사라질 때
    public let elementExitMillis: Int
    /// 목록 항목이 차례로 나타날 때 항목 하나
    public let listItemEnterMillis: Int
    /// 목록 항목 사이의 시작 간격
    public let listItemStaggerMillis: Int
    public let nudgeDimEnterMillis: Int
    public let nudgeCardDelayMillis: Int
    public let nudgeCardEnterMillis: Int
    public let nudgeExitMillis: Int
    /// 이보다 빨리 끝나는 로딩은 골격과 진행 표시를 띄우지 않습니다.
    public let progressAppearDelayMillis: Int
    /// 진행 표시가 사라지는 시간이자 그 뒤 불러온 내용이 나타나는 시간입니다(Android screenTransition).
    public let contentRevealMillis: Int
    /// 탭에 들어온 뒤 떠난 탭의 막대 버튼을 이 탭의 버튼으로 바꾸기까지 기다리는 시간입니다. 막대가 자리 잡기 전에 바꾸면
    /// 버튼만 변형되지 않고 제목까지 막대 전체가 흐려졌다 다시 나타납니다(iOS 27.2 시뮬레이터 녹화에서 0은 그랬고 100은
    /// 버튼만 변형됨).
    public let toolbarAccessoryDelayMillis: Int
    /// 로딩 골격이 불투명도 1과 0.5 사이를 한 방향으로 오가는 시간
    public let skeletonPulseMillis: Int
    /// 당겨서 새로고침 표시자를 응답이 빨라도 유지하는 최소 시간
    public let refreshMinimumMillis: Int
    /// 로그인 배경 그림 한 장을 보여 주는 시간
    public let loginBackdropHoldMillis: Int
    /// 로그인 배경 그림이 다음 장으로 겹쳐 바뀌는 시간
    public let loginBackdropCrossfadeMillis: Int
    /// 로그인 가입 혜택 배지가 한 방향으로 떠오르거나 내려앉는 시간
    public let floatingBadgeMillis: Int
    /// 탐색 칸에서 새 표지가 겹쳐 나타나는 시간, 대각선 한 칸마다 늦추는 시간과 그 상한입니다.
    public let tileSwapMillis: Int
    public let tileSwapWaveStepMillis: Int
    public let tileSwapWaveMaxMillis: Int
    /// 새 표지가 나타나기 시작하는 배율입니다.
    public let tileSwapStartScale: CGFloat
    /// 제작 안내 대화창이 커지며 나타나는 시간과 시작 배율입니다.
    public let dialogEnterMillis: Int
    public let dialogEnterStartScale: CGFloat
    /// 제작 대기의 순환 문구와 글자 위를 지나는 밝은 띠의 한 주기입니다.
    public let shimmerCycleMillis: Int
    /// 채팅 응답 대기 문구가 다음 문구로 넘어가는 간격입니다.
    public let cyclingPhraseMillis: Int
    /// 채팅 "다음 내용 준비 중" 위를 반짝임 띠가 한 번 지나가는 시간입니다.
    public let writingShimmerMillis: Int
    /// 제작 대기 문구가 바뀔 때 글자마다 늦게 떠오르는 간격입니다.
    public let phraseLetterStaggerMillis: Int
    /// 제작 대기 문구 앞 점 세 개가 한 번 떠올랐다 내려오는 주기와 점마다 늦는 시간입니다.
    public let phraseDotCycleMillis: Int
    public let phraseDotDelayMillis: Int
    /// 제작 지연 힌트의 구분선 뒤 문구가 나오기까지의 범위와 나타나는 시간입니다.
    public let hintRevealMinMillis: Int
    public let hintRevealMaxMillis: Int
    public let hintEnterMillis: Int
    /// 스플래시입니다. 마스코트 몸 선을 한 획으로 그리는 시간(끝의 `splashEyesMillis` 동안 눈이 나타남), 다 그린 뒤
    /// 깜빡이기까지의 쉼, 한 번 깜빡이는 시간과 첫 화면으로 겹쳐 넘어가는 시간입니다. 모두 더해 1초 안쪽입니다.
    public let splashDrawMillis: Int
    public let splashEyesMillis: Int
    public let splashBlinkDelayMillis: Int
    public let splashBlinkMillis: Int
    public let splashExitMillis: Int

    static let standard = ManyakMotion(
        elementEnterMillis: 200,
        elementExitMillis: 150,
        listItemEnterMillis: 300,
        listItemStaggerMillis: 80,
        nudgeDimEnterMillis: 550,
        nudgeCardDelayMillis: 200,
        nudgeCardEnterMillis: 450,
        nudgeExitMillis: 300,
        progressAppearDelayMillis: 300,
        contentRevealMillis: 150,
        toolbarAccessoryDelayMillis: 150,
        skeletonPulseMillis: 700,
        refreshMinimumMillis: 300,
        loginBackdropHoldMillis: 4000,
        loginBackdropCrossfadeMillis: 1200,
        floatingBadgeMillis: 1200,
        tileSwapMillis: 420,
        tileSwapWaveStepMillis: 45,
        tileSwapWaveMaxMillis: 450,
        tileSwapStartScale: 0.96,
        dialogEnterMillis: 250,
        dialogEnterStartScale: 0.95,
        shimmerCycleMillis: 4000,
        cyclingPhraseMillis: 4000,
        writingShimmerMillis: 2000,
        phraseLetterStaggerMillis: 25,
        phraseDotCycleMillis: 1000,
        phraseDotDelayMillis: 160,
        hintRevealMinMillis: 1000,
        hintRevealMaxMillis: 2000,
        hintEnterMillis: 500,
        splashDrawMillis: 520,
        splashEyesMillis: 120,
        splashBlinkDelayMillis: 80,
        splashBlinkMillis: 160,
        splashExitMillis: 200
    )

    /// 행을 펼치고 접는 튕김 없는 스프링입니다. 채팅 시작 시트의 행과 접는 입력이 씁니다.
    public var expand: Animation {
        .spring(duration: 0.3, bounce: 0)
    }

    /// 같은 막대 안에서 버튼이 들고 날 때의 시스템 기본 스프링입니다. 내비게이션 바가 화면을 쌓을 때 버튼 바탕이 이웃
    /// 바탕에서 갈라지고 합쳐지는 움직임과 같습니다.
    public var toolbarItemMorph: Animation {
        .default
    }

    /// 천천히 멈추는 감속 곡선입니다. 새로 들어온 요소가 제자리에 내려앉는 느낌을 줍니다. Android, 웹과 같은 곡선입니다.
    public func settle(millis: Int) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: Double(millis) / 1000)
    }
}
