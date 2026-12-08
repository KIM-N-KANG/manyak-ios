<!-- ① 히어로: 로고 제목, 한 줄 소개, 플랫폼 전환 줄, 링크 배지, 상태 배지, 대표 화면 -->
<div align="center">

<h1><img src="docs/readme/logo.svg" alt="마냑" height="72"></h1>

**나만의 스토리를 만들고 채팅으로 이어가는 AI 스토리챗**

[Web](https://github.com/KIM-N-KANG/manyak-web) &nbsp;&nbsp;|&nbsp;&nbsp; [Android](https://github.com/KIM-N-KANG/manyak-android) &nbsp;&nbsp;|&nbsp;&nbsp; **iOS**

[![Web](https://img.shields.io/badge/Web-manyak.app-05A66B?style=for-the-badge&logo=googlechrome&logoColor=white)](https://manyak.app)
[![Google Play](https://img.shields.io/badge/Google_Play-Download-414141?style=for-the-badge&logo=googleplay&logoColor=white)](https://play.google.com/store/apps/details?id=app.manyak)
![App Store](https://img.shields.io/badge/App_Store-Coming_soon-0D96F6?style=for-the-badge&logo=appstore&logoColor=white)

[![Last commit](https://img.shields.io/github/last-commit/KIM-N-KANG/manyak-ios/dev?style=flat-square)](https://github.com/KIM-N-KANG/manyak-ios/commits/dev)
![iOS](https://img.shields.io/badge/iOS-26%2B-000000?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)
![AI·SW Maestro](https://img.shields.io/badge/AI%C2%B7SW_Maestro-17th-1F2937?style=flat-square)

<img src="docs/readme/screen-home.png" alt="홈" width="22%">&nbsp;
<img src="docs/readme/screen-create.png" alt="스토리 만들기" width="22%">&nbsp;
<img src="docs/readme/screen-detail.png" alt="스토리 상세" width="22%">&nbsp;
<img src="docs/readme/screen-chat.png" alt="채팅" width="22%">

</div>

<!-- ② 소개: 2~3문장과 프로젝트 정보 표 -->
## 소개

키워드를 고르면 AI가 스토리와 주변 인물 이미지를 만들고, 사용자는 그 스토리 속 인물과 채팅으로 이야기를 이어갑니다. 대화에 따라 인물의 표정과 장소가 바뀌는 실시간 이미지를 지원합니다. 이 레포지토리는 App Store 출시를 준비하고 있는 iOS 앱입니다.

| 항목 | 내용                                  |
| ---- | ------------------------------------- |
| 기간 | 2026.11 ~ 진행 중                     |
| 소속 | AI·SW마에스트로 17기, 팀 김앤강       |
| 배포 | App Store 출시 준비 중 (TestFlight)   |

<!-- ③ 아키텍처: stack-diagram 그림 -->
## 아키텍처

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/architecture-dark.png">
  <img src="docs/readme/architecture.png" alt="마냑 iOS 아키텍처: Presentation 계층의 SwiftUI 화면이 MviStore에 Intent를 보내고 State를 받는다. MviStore는 Domain 계층의 Repository 프로토콜을 부르고, Data 계층의 Repository 구현이 이를 구현해 URLSession으로 OCI의 마냑 API를, GRDB와 Keychain으로 로컬 저장소를 쓴다. 아래는 앱 타깃이 Feature 타깃 12개에, Feature가 Core 타깃에 의존하는 ManyakKit 로컬 패키지 구성이다." width="100%">
</picture>

<!-- ④ 기술 스택: 분류별 배지 표 -->
## 기술 스택

| Category             | Stack |
| -------------------- | ----- |
| Language             | ![Swift](https://img.shields.io/badge/Swift_6-F05138?style=flat-square&logo=swift&logoColor=white) |
| UI                   | ![SwiftUI](https://img.shields.io/badge/SwiftUI-0D96F6?style=flat-square&logo=swift&logoColor=white) ![UIKit](https://img.shields.io/badge/UIKit-2396F3?style=flat-square&logo=apple&logoColor=white) ![Nuke](https://img.shields.io/badge/Nuke-1F2937?style=flat-square) |
| State Management     | ![Observation](https://img.shields.io/badge/Observation-000000?style=flat-square&logo=apple&logoColor=white) |
| Architecture         | ![MVI](https://img.shields.io/badge/MVI-1F2937?style=flat-square) ![Multi-module](https://img.shields.io/badge/Multi--module_(SwiftPM)-1F2937?style=flat-square) |
| Dependency Injection | ![Constructor Injection](https://img.shields.io/badge/Constructor_Injection-1F2937?style=flat-square) |
| Concurrency          | ![Swift Concurrency](https://img.shields.io/badge/Swift_Concurrency-F05138?style=flat-square&logo=swift&logoColor=white) |
| Networking           | ![URLSession](https://img.shields.io/badge/URLSession_(SSE)-000000?style=flat-square&logo=apple&logoColor=white) |
| Local Storage        | ![GRDB](https://img.shields.io/badge/GRDB-003B57?style=flat-square&logo=sqlite&logoColor=white) ![Keychain](https://img.shields.io/badge/Keychain-000000?style=flat-square&logo=apple&logoColor=white) |
| Authentication       | ![Sign in with Apple](https://img.shields.io/badge/Sign_in_with_Apple-000000?style=flat-square&logo=apple&logoColor=white) ![Google Sign-In](https://img.shields.io/badge/Google_Sign--In-4285F4?style=flat-square&logo=google&logoColor=white) ![Kakao SDK](https://img.shields.io/badge/Kakao_SDK-FFCD00?style=flat-square&logo=kakao&logoColor=000000) |
| In-App Purchase      | ![StoreKit 2](https://img.shields.io/badge/StoreKit_2-0D96F6?style=flat-square&logo=appstore&logoColor=white) |
| Push Notification    | ![APNs](https://img.shields.io/badge/APNs-000000?style=flat-square&logo=apple&logoColor=white) ![FCM](https://img.shields.io/badge/FCM-DD2C00?style=flat-square&logo=firebase&logoColor=white) |
| Crash Reporting      | ![Crashlytics](https://img.shields.io/badge/Crashlytics-DD2C00?style=flat-square&logo=firebase&logoColor=white) |
| Product Analytics    | ![Amplitude](https://img.shields.io/badge/Amplitude-1E61F0?style=flat-square) |
| Testing              | ![Swift Testing](https://img.shields.io/badge/Swift_Testing-F05138?style=flat-square&logo=swift&logoColor=white) ![StoreKitTest](https://img.shields.io/badge/StoreKitTest-0D96F6?style=flat-square&logo=appstore&logoColor=white) |
| Code Quality         | ![swift-format](https://img.shields.io/badge/swift--format-F05138?style=flat-square&logo=swift&logoColor=white) ![SwiftLint](https://img.shields.io/badge/SwiftLint-1F2937?style=flat-square) |
| Build                | ![Xcode](https://img.shields.io/badge/Xcode_27-147EFB?style=flat-square&logo=xcode&logoColor=white) ![Swift Package Manager](https://img.shields.io/badge/Swift_Package_Manager-F05138?style=flat-square&logo=swift&logoColor=white) |
| CI/CD                | ![Xcode Cloud](https://img.shields.io/badge/Xcode_Cloud-147EFB?style=flat-square&logo=xcode&logoColor=white) ![TestFlight](https://img.shields.io/badge/TestFlight-0D96F6?style=flat-square&logo=appstore&logoColor=white) |

<!-- ⑤ 폴더 구조: 트리와 구조 규칙 -->
## 폴더 구조

```text
manyak-ios/
├── App/
│   ├── Manyak/               # 앱 진입점, AppServices 조립, 라우터, 탭 셸, SDK 어댑터, 디버그 도구
│   ├── ManyakAppTests/       # StoreKit 결제 앱 호스트 테스트
│   ├── ci_scripts/           # Xcode Cloud 빌드 스크립트
│   └── Manyak.xcodeproj
├── Core/                     # 기반 타깃 8개
│   ├── ManyakCommon/         # 공용 포트, DomainError, MviStore
│   ├── ManyakDesignSystem/   # ManyakTheme 토큰, 컴포넌트, 폰트, Nuke 이미지 로딩
│   ├── ManyakNavigation/     # 라우트와 탭, 앱 링크, 푸시 진입 해석
│   ├── ManyakNetwork/        # URLSession 요청 계층, 공통 헤더, 오류 변환
│   ├── ManyakAnalytics/      # 분석, 오류 수집 포트와 이벤트 목록
│   ├── ManyakAuth/           # 세션, Keychain 토큰, 로그인 포트, 앱 버전 확인
│   ├── ManyakReport/         # 스토리 신고
│   └── ManyakTesting/        # 테스트용 Fake
├── Feature/                  # 기능 타깃 12개. 기능끼리는 서로 의존하지 않음
│   └── ManyakHome/ ManyakChat/ ManyakCreate/ ManyakStory/ ManyakStudio/ ManyakCredit/ ...
├── Tests/                    # 타깃별 Swift Testing 테스트
├── Config/                   # xcconfig, Info.plist, entitlements, StoreKit 설정
├── scripts/                  # 빌드, 테스트, 린트, 전체 검증 스크립트
├── Package.swift             # 로컬 SwiftPM 패키지 ManyakKit
└── AGENTS.md                 # 에이전트 작업 규칙
```

- 타깃 사이 의존은 `Package.swift`에 선언하고 컴파일러가 강제합니다. 기능 타깃은 기반 타깃에만 의존합니다.
- 타깃 안에는 `Entity`, `Domain`, `Data`, `Presentation` 중 실제로 필요한 레이어만 둡니다. 외부 SDK 타입은 소유 타깃 밖으로 공개하지 않고, 분석, 푸시, 로그인 SDK는 앱 타깃이 포트를 구현합니다.
- 화면 상태는 공용 `MviStore`를 상속해 Intent, State, Effect의 단방향 흐름을 따릅니다.

<!-- ⑥ 브랜치 전략: 브랜치 그림과 표 -->
## 브랜치 전략

Git Flow를 바탕으로 `develop` 대신 `dev`를 씁니다. `main`에 머지하면 Xcode Cloud가 아카이브해 TestFlight에 올립니다.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/branch-strategy-dark.png">
  <img src="docs/readme/branch-strategy.png" alt="브랜치 전략: 기능 브랜치는 dev에서 갈라져 dev로 squash 머지한다. release 브랜치는 dev에서 갈라져 main과 dev에 머지 커밋으로 합쳐지고, Xcode Cloud가 main 머지 커밋을 아카이브한다. hotfix 브랜치는 main에서 갈라져 main과 dev에 합쳐진다." width="100%">
</picture>

| 브랜치                       | 분기 기준 | 머지 대상     | 머지 방식                                    | 배포                  |
| ---------------------------- | --------- | ------------- | -------------------------------------------- | --------------------- |
| `main`                       |           |               |                                              | TestFlight, App Store |
| `dev`                        |           |               |                                              |                       |
| `{tag}/KNK-123-short-title`  | `dev`     | `dev`         | Squash                                       |                       |
| `release/vX.Y.Z`             | `dev`     | `main`, `dev` | Merge commit                                 |                       |
| `hotfix/KNK-123-short-title` | `main`    | `main`, `dev` | Merge commit. `main` 머지 뒤 patch 버전 태그 |                       |

- `{tag}`는 작업 종류입니다: `feat`, `fix`, `docs`, `design`, `cicd`, `refactor`, `chore`
- 커밋 메시지는 `[KNK-123] Feat: 설명`처럼 Jira 키를 앞에 붙입니다.
- `release` 브랜치에서는 `MARKETING_VERSION`만 올립니다. 빌드 번호는 Xcode Cloud의 `CI_BUILD_NUMBER`를 쓰고 다시 쓰지 않습니다.
- 같은 빌드를 TestFlight 내부 테스트로 검수한 뒤 외부 테스트와 App Store 심사에 함께 올리고, 두 번째 버전부터는 단계적 출시를 씁니다.

<!-- ⑦ 시작하기: 요구사항, 실행, 설정 키, 명령 -->
## 시작하기

**요구사항**: Xcode 27 이상(27.2 권장), iOS 26 이상 iPhone 시뮬레이터, python3

```bash
git config core.hooksPath .githooks                          # 푸시 전 전체 검증 훅 켜기
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # 로그인, 분석 키 채우기
open App/Manyak.xcodeproj                                    # Manyak 스킴 실행
```

Debug 빌드는 개발 서버(`dev-api.manyak.app`)를 씁니다. 키가 비어 있어도 빌드는 되고, 해당 기능만 실행 중에 실패합니다. 실기기 서명 팀이나 로컬 API 주소는 `Config/Local.example.xcconfig`를 `Config/Local.xcconfig`로 복사해 채웁니다.

| `Config/Secrets.xcconfig` 키                | 설명                              |
| ------------------------------------------- | --------------------------------- |
| `GOOGLE_IOS_CLIENT_ID_DEBUG`, `_RELEASE`    | Google 로그인 iOS 클라이언트 ID   |
| `GOOGLE_SERVER_CLIENT_ID_DEBUG`, `_RELEASE` | Google 로그인 서버 클라이언트 ID  |
| `KAKAO_NATIVE_APP_KEY_DEBUG`, `_RELEASE`    | 카카오 네이티브 앱 키             |
| `AMPLITUDE_API_KEY_DEBUG`, `_RELEASE`       | Amplitude 키                      |

| 명령                        | 설명                                                               |
| --------------------------- | ------------------------------------------------------------------ |
| `scripts/verify.sh`         | 린트, 패키지 단위 테스트, 앱 빌드, 앱 호스트 테스트를 한 번에 검증 |
| `scripts/build.sh`          | 시뮬레이터 Debug 앱 빌드                                           |
| `scripts/test.sh [<타깃>Tests]` | 패키지 단위 테스트 (Swift Testing)                                 |
| `scripts/test-app.sh`       | StoreKit 앱 호스트 테스트                                          |
| `scripts/lint.sh`           | swift-format, SwiftLint 검사                                       |
| `scripts/format.sh`         | swift-format 적용                                                  |

<!-- ⑧ 문서: 레포지토리 안 문서와 하네스 링크. 하네스는 절대 URL -->
## 문서

| 문서                                                                                                    | 내용                                          |
| ------------------------------------------------------------------------------------------------------- | --------------------------------------------- |
| [AGENTS.md](AGENTS.md)                                                                                  | 코드 규칙, 명령, 검증, 에이전트 작업 규칙     |
| [.agents/skills](.agents/skills)                                                                        | 브랜치, 커밋, PR, 릴리스, 리뷰 스킬           |
| [기능 스펙](https://github.com/KIM-N-KANG/knk-harness/blob/dev/docs/spec/AGENTS.md)                     | 도메인별 사용자 스토리, 화면, 구현 설계, 검증 |
| [iOS 플랫폼 기반](https://github.com/KIM-N-KANG/knk-harness/blob/dev/docs/platform/CLIENT/IOS/AGENTS.md) | 아키텍처, 상태 관리, 실행, 검증, 배포 규칙    |

<!-- ⑨ 관련 레포지토리: 세 클라이언트 README에 같은 표 -->
## 관련 레포지토리

| 레포지토리 | 설명 |
| ------ | ---- |
| [manyak-web](https://github.com/KIM-N-KANG/manyak-web) | 웹 클라이언트 (Next.js, React) |
| [manyak-android](https://github.com/KIM-N-KANG/manyak-android) | Android 앱 (Kotlin, Jetpack Compose) |
| [manyak-server](https://github.com/KIM-N-KANG/manyak-server) | API 서버 (Kotlin, Spring Boot) |
| [manyak-ai](https://github.com/KIM-N-KANG/manyak-ai) | AI 서버 (Python, FastAPI) |
| [knk-harness](https://github.com/KIM-N-KANG/knk-harness) | 기능 스펙과 에이전트 공통 하네스 |
