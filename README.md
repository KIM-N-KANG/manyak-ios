# manyak-ios

마냑 iOS 앱 저장소입니다.

## 기술 스택

| 분류 | 사용 기술 |
| --- | --- |
| 언어, 빌드 | Swift 6 언어 모드, Xcode 27 이상, 최소 배포 대상 iOS 26 |
| UI | SwiftUI, Observation, 자체 디자인 시스템 |
| 모듈 | Swift Package Manager 로컬 패키지 하나(`Package.swift`) |
| 상태 관리 | Observation 위의 MVI(`MviStore`) |
| 의존성 주입 | 라이브러리 없이 생성자 주입과 앱 타깃의 조립 객체 |
| 정적 검사 | swift-format, SwiftLint |
| 테스트 | Swift Testing(단위), XCUITest(UI) |

네트워크, 로컬 저장, 이미지, 인증, 관측에 쓰는 라이브러리는 해당 타깃을 구현할 때 추가합니다. 선택과 이유는 [하네스 IOS 기반](../knk-harness/docs/platform/CLIENT/IOS/AGENTS.md)에 있습니다.

## 폴더 구조

```text
manyak-ios/
├── App/
│   ├── Manyak.xcodeproj/      # 유일한 실행 타깃 Manyak
│   └── Manyak/                # 앱 진입, 조립, 라우터, 메인 셸
├── Package.swift              # 로컬 패키지 ManyakKit: 모든 라이브러리와 테스트 타깃
├── Core/                      # 여러 기능이 함께 쓰는 기반
│   ├── ManyakCommon/          # 공용 포트, DomainError, MviStore, 공용 저장
│   ├── ManyakDesignSystem/    # ManyakTheme, 공용 컴포넌트, 글꼴, 아이콘
│   ├── ManyakNavigation/      # 라우트 값, 앱 열기 링크와 푸시 진입 해석
│   ├── ManyakNetwork/         # 요청 계층, 공통 헤더, 오류 변환
│   ├── ManyakAnalytics/       # 분석과 크래시 수집 어댑터
│   ├── ManyakAuth/            # 세션, 토큰, 제공자 로그인
│   ├── ManyakReport/          # 여러 기능이 함께 쓰는 신고
│   └── ManyakTesting/         # 테스트 전용: 대역, 조작 가능한 시계, 공용 Fake
├── Feature/                   # 화면 기능. 기능끼리는 의존하지 않음
│   ├── ManyakHome/, ManyakStory/, ManyakStudio/
│   ├── ManyakOnboarding/
│   ├── ManyakChat/
│   ├── ManyakCreate/
│   ├── ManyakMy/
│   ├── ManyakCredit/
│   ├── ManyakNotification/, ManyakNotice/
│   └── ManyakLogin/, ManyakLegal/
├── Tests/                     # 타깃별 단위 테스트 <타깃>Tests
├── Config/                    # xcconfig, Info.plist, 예시 파일
└── scripts/                   # 린트, 포맷, 테스트, 빌드 명령
```

구조, 계층과 의존 규칙의 정본은 [하네스 iOS 컴포넌트 구조](../knk-harness/docs/platform/CLIENT/IOS/1-COMPONENT-ARCHITECTURE.md)입니다.

## 실행하기

### 사전 요구사항

- **Xcode 27 이상**과 iOS 26 이상 시뮬레이터. swift-format이 Xcode에 들어 있어 포맷 검사 결과를 Xcode Cloud와 맞추려면 27.2를 씁니다.
- **SwiftLint**: 0.65.1로 고정합니다. `scripts/swiftlint.sh`가 처음 실행될 때 GitHub 릴리스의 바이너리를 받아 SHA-256을 확인한 뒤 `build/tools/`에 두므로 따로 설치하지 않습니다. 로컬과 Xcode Cloud가 같은 버전을 씁니다.
- 백엔드 서버는 따로 띄우지 않아도 됩니다. 기본값이 공용 개발 서버(`https://dev-api.manyak.app`)입니다.

### 설치 및 실행

```bash
# 제공자와 분석 키 파일 생성
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig

# Xcode에서 열기
open App/Manyak.xcodeproj
```

`Manyak` 스킴으로 시뮬레이터에서 실행합니다. `Config/Secrets.xcconfig`를 채우지 않아도 빌드와 실행은 되지만 해당 제공자 로그인과 분석이 실행할 때 실패합니다. 키는 팀에서 받아 채웁니다.

| 키 | 설명 |
| --- | --- |
| `GOOGLE_IOS_CLIENT_ID_DEBUG` | 구글 **iOS 클라이언트 ID** |
| `GOOGLE_SERVER_CLIENT_ID_DEBUG` | 구글 **서버(웹) 클라이언트 ID**. ID 토큰의 대상으로 씁니다 |
| `KAKAO_NATIVE_APP_KEY_DEBUG` | 카카오 **네이티브 앱 키**. REST API 키가 아닙니다 |
| `AMPLITUDE_API_KEY_DEBUG` | Amplitude API 키 |

로컬 서버에 붙이거나 실기기에서 실행하려면 `Config/Local.example.xcconfig`를 `Config/Local.xcconfig`로 복사해 채웁니다. 값이 든 `Secrets.xcconfig`와 `Local.xcconfig`는 커밋하지 않습니다.

## 주요 명령

| 명령 | 설명 |
| --- | --- |
| `scripts/lint.sh` | swift-format 검사와 SwiftLint |
| `scripts/format.sh` | 포맷 자동 수정 |
| `scripts/test.sh` | 시뮬레이터 단위 테스트 전체 |
| `scripts/test.sh <타깃>Tests` | 한 테스트 타깃만 |
| `scripts/build.sh` | 시뮬레이터용 Debug 빌드 |
| `scripts/test-app.sh` | 앱 호스트 테스트. 로컬 StoreKit 구성 파일(`Config/Manyak.storekit`)로 결제 구현 확인 |
| `scripts/verify.sh` | PR 전 전체 검증(린트, 전체 단위 테스트, 앱 빌드, 앱 호스트 테스트) |

PR 검증 CI는 두지 않습니다. PR을 올리기 전에 `scripts/verify.sh`를 로컬에서 통과시키고 출력을 PR 본문에 남깁니다. 저장소를 받은 뒤 한 번 `git config core.hooksPath .githooks`를 실행하면 `pre-push` 훅이 검증 기록이 없는 코드 push를 막고 그 자리에서 `scripts/verify.sh`를 돌립니다. 출시 빌드는 Xcode Cloud가 `main` 변경마다 Archive하고 서명해 TestFlight 내부 테스트에 올립니다. 커밋하지 않는 xcconfig는 `App/ci_scripts/ci_post_clone.sh`가 워크플로 환경 변수로 만듭니다. Xcode Cloud 워크플로는 Xcode 27.2를 고릅니다. 다르면 `ci_post_clone.sh`가 멈춥니다.

## 문서

| 문서 | 내용 |
| --- | --- |
| `AGENTS.md` | 이 저장소의 작업 규칙 |
| `.agents/skills/` | 에이전트 스킬 원본 |
| [IOS 기반](../knk-harness/docs/platform/CLIENT/IOS/AGENTS.md) | 앱 기술 구조, 상태 수명, 요청 흐름, 배포 |
| [공통 UI IOS](../knk-harness/docs/ui/IOS/AGENTS.md) | 앱 셸, 내비게이션, 테마, 외부 진입 |

기능별 사용자 계약, 구조와 검증은 [도메인 목록](../knk-harness/docs/spec/AGENTS.md)에서 해당 CLIENT와 IOS 세트를 찾아 확인합니다. 결정 이유는 각 세트의 DECISIONS에 보존합니다. 변경 순서, 실행 결과, 관련 티켓과 검증 근거는 해당 PR에 남깁니다.
