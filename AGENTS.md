# 기본 지침

작업을 시작하기 전에 `../knk-harness` 경로에 있는 하네스 레포지토리를 먼저 확인하세요.

## 정본 문서

[도메인 목록](../knk-harness/docs/spec/AGENTS.md)에서 관련 도메인을 선택하고 `CLIENT/` 공통 문서와 `CLIENT/IOS/`를 단계마다 함께 확인합니다. 사용자 목표와 ID는 공통 문서가 소유하며 플랫폼 구현과 검증은 IOS에 둡니다.

| 확인할 것 | 위치 |
| --- | --- |
| 공용 사용자 계약과 셸 | [공통 UI](../knk-harness/docs/ui/AGENTS.md), [공통 UI IOS](../knk-harness/docs/ui/IOS/AGENTS.md) |
| iOS 기반과 공용 검증 | [IOS 기반](../knk-harness/docs/platform/CLIENT/IOS/AGENTS.md) |
| 타깃 소유권과 의존 방향 | [컴포넌트 구조](../knk-harness/docs/platform/CLIENT/IOS/1-COMPONENT-ARCHITECTURE.md) |
| 상태 관리와 로컬 저장 | [상태 관리](../knk-harness/docs/platform/CLIENT/IOS/2-STATE-MANAGEMENT.md) |
| 결정 당시 맥락과 이유 | 해당 CLIENT와 IOS의 `DECISIONS.md` |
| 릴리스와 배포 | [iOS 배포](../knk-harness/docs/platform/CLIENT/IOS/5-DEPLOYMENT.md) |
| 기술 스택과 로컬 준비 | [README](README.md) |
| 옮겨 올 Android 원본 | `../manyak-android`의 커밋 `ccc93f77`(v1.9.2) |
| 기능별 계획과 실행 결과 | 해당 기능의 PR 본문 |
| 서버 API의 실제 필드와 상태 코드 | [dev Swagger](https://dev-api.manyak.app/swagger-ui/index.html), [OpenAPI JSON](https://dev-api.manyak.app/v3/api-docs) |

- 공통 결정은 하네스에 쓰고 이 레포에는 포인터만 둡니다. 같은 결정을 두 곳에 두지 않습니다.
- 하네스 문서를 읽을 때는 해당 절이 `dev`에 병합됐는지 확인하세요. 미병합 브랜치 내용을 정본으로 오인하면 잘못된 전제 위에서 작업하게 됩니다.
- **API 구현 확인은 Swagger를 직접 봅니다.** 승인된 계약은 해당 도메인의 BACKEND 문서에서 확인합니다. 응답 필드 유무, 타입, 상태 코드는 Swagger 또는 `../manyak-server` 코드로 확인합니다. Swagger와 코드는 구현 사실의 근거입니다. 승인된 제품, API 계약과 다르면 차이를 기록하고 실제 오류인지 승인된 변경인지 확인한 뒤 해당 정본을 정정합니다.
- 문구는 Android 앱과 같은 문장을 씁니다. 원본은 Android 각 모듈의 `src/main/res/values/strings.xml`입니다.

## 작업 방식

- 기능 작업은 관련 spec과 design을 전체로 읽고 목표, 계약, 적용 범위를 확인합니다. 승인된 계약은 spec, 중요한 선택 이유는 `DECISIONS.md`에 둡니다. 변경 순서, 검증, 복구 방법은 저장소에 계획 문서로 두지 않고 PR 본문에 남깁니다. spec에는 Phase, 구현 상태, Jira, 작업 순서를 넣지 않습니다.
- 지라 티켓을 임의로 새로 만들지 않습니다. 브랜치 준비를 요청받으면 하네스와 구현 저장소에 같은 Jira 키를 사용합니다. 별도 브랜치 요청이 없으면 각 저장소의 현재 브랜치에서 작업합니다.
- 구현을 요청받았으면 중간에 되묻지 말고 판단해서 끝까지 진행합니다. 되돌리기 비싼 결정(새 API 계약, 저장 스키마, 인증, 권한, 출시 뒤 바꿀 수 없는 저장 식별자)만 확인을 받습니다.
- 문제를 찾아 달라고 한 작업은 고치지 말고 먼저 정리해 보고합니다.
- 명세와 다르게 구현해야 하면 명세를 임의로 바꾸지 않고 위치와 영향을 보고합니다.

## Git

- 브랜치, 커밋, PR, 머지는 레포 스킬 `create-branch`, `create-commit`, `create-pr`, `merge-pr`로 합니다. 앞의 셋은 하네스 공통 스킬을 읽어 따르는 연결 스킬이고, 커밋 제목 형식(명사형), 필수 검증, PR 전 리뷰처럼 이 저장소에서 더하는 규칙을 담습니다. 하네스 공통 스킬은 이 저장소에서 고치지 않습니다.
- `dev`와 `main`은 직접 push할 수 없고 PR로만 바꿉니다.
- `Co-Authored-By: Claude`, "Generated with Claude Code" 같은 귀속 문구를 커밋과 PR에 넣지 않습니다.
- **`git push`와 PR 생성은 명시적으로 요청받기 전에 하지 않습니다.** 완료 보고에 "푸시할까요?" 같은 제안도 붙이지 않습니다.

## 에이전트 스킬

- 스킬 원본은 `.agents/skills/`에 두고 `.claude/skills/`에는 같은 이름의 심볼릭 링크만 둡니다.
- Xcode가 제공하는 스킬은 저장소에 커밋하지 않고 개인 환경에만 둡니다. 저장소 스킬은 그 스킬이 없어도 끝까지 실행되게 씁니다.

## 코드 규칙

- 색, 타이포그래피, 간격, 모서리, 크기, 모션은 `ManyakTheme` 접근자로만 읽습니다. 팔레트 원시 색이나 SwiftUI 기본 글꼴과 강조색을 화면 코드에서 직접 쓰지 않습니다. 토큰에 없는 값이 필요하면 `ManyakDesignSystem`의 토큰 파일을 고칩니다.
- 사용자에게 보이는 문자열은 소유 타깃의 String Catalog(`.xcstrings`)에 둡니다. 소유 기준은 하네스 컴포넌트 구조를 따릅니다. 화면 코드에 문구를 직접 쓰지 않습니다.
- 코드 주석에 `하네스 1-2`, `I-005`, `CHAT-IOS-07` 같은 스펙 참조를 넣지 않습니다. 코드만 보고는 알 수 없는 이유만 남기고, 핵심 결정 근거는 하네스의 해당 `DECISIONS.md`에 결정 단위로 추가합니다.
- 화면 Store는 `ManyakCommon`의 `MviStore`를 씁니다(Intent → 부수효과 → Event → `reduce` → State, 일회성 출력은 Effect). `reduce`는 순수 함수입니다.
- 의존성 주입 라이브러리, 전역 싱글턴과 서비스 로케이터를 두지 않습니다. 앱 타깃의 조립 객체가 앱 수명 객체를 한 번 만들고 생성자로 넘깁니다.
- 내비게이션 경로는 앱 타깃 라우터만 바꿉니다. 기능 화면은 이동 콜백을 받고 기능 타깃끼리 직접 참조하지 않습니다. 라우트 값은 `ManyakNavigation` 한 곳에 둡니다.
- 오류는 `ManyakCommon`의 `DomainError`로 올리고 문구는 `ManyakCommon` 한 곳에서 붙입니다.
- 서드파티 SDK의 타입은 소유 타깃 밖으로 공개하지 않습니다.
- Swift 6 언어 모드의 엄격한 동시성 검사를 끄지 않습니다. `@unchecked Sendable`과 `nonisolated(unsafe)`는 이유를 주석으로 남깁니다.
- 두 번째 사용처가 생기기 전에는 공용 컴포넌트를 `ManyakDesignSystem`으로 올리지 않습니다.
- iOS 27 전용 API는 가용성 분기로 감싸서도 쓰지 않습니다.

## 저장소 구조

타깃 소유권, 계층과 의존 규칙은 하네스 [컴포넌트 구조](../knk-harness/docs/platform/CLIENT/IOS/1-COMPONENT-ARCHITECTURE.md)를 따릅니다. 실제 타깃 선언은 `Package.swift`를 확인하세요.

| 위치 | 내용 |
| --- | --- |
| `App/Manyak.xcodeproj` | 유일한 실행 타깃 `Manyak`. 로컬 패키지의 제품에 의존 |
| `App/Manyak/` | 앱 타깃 소스. Xcode의 폴더 동기화 그룹이라 파일을 추가해도 프로젝트 파일을 고치지 않음 |
| `Package.swift` | 로컬 패키지 `ManyakKit`. 모든 라이브러리 타깃과 테스트 타깃 선언 |
| `Core/<타깃>` | 기반 타깃과 `ManyakReport`, 테스트 전용 `ManyakTesting` |
| `Feature/<타깃>` | 기능 타깃. 기능 타깃끼리는 의존하지 않음 |
| `Tests/<타깃>Tests` | 타깃별 단위 테스트(Swift Testing) |
| `Config/` | 공용 xcconfig, `Info.plist`, 비밀값과 개발자별 설정의 예시 파일 |
| `scripts/` | 린트, 포맷, 테스트, 빌드 명령 |

- 타깃 사이 의존은 `Package.swift`에 선언한 것만 컴파일됩니다. 하네스의 허용 의존 표에 없는 의존을 추가하지 않습니다.
- 타깃을 추가, 삭제, 이름 변경하면 `Package.swift`, 소스 폴더, `Tests/<타깃>Tests`를 같은 커밋에서 바꿉니다. 앱이 새 제품에 의존하면 `App/Manyak.xcodeproj`의 패키지 제품 의존도 함께 바꿉니다.
- 같은 타깃 안의 `Entity`, `Domain`, `Data`, `Presentation` 폴더 규칙은 컴파일러가 막지 않으므로 PR 리뷰에서 확인합니다.
- `ManyakTesting`은 테스트 타깃만 의존합니다. 한 타깃만 쓰는 Fake는 그 타깃의 테스트 폴더에 둡니다.

## 명령어

```bash
scripts/lint.sh                      # swift-format 검사와 SwiftLint. 위반이 있으면 실패
scripts/swiftlint.sh                 # 고정 버전 SwiftLint(0.65.1)를 받아 체크섬 확인 후 실행
scripts/format.sh                    # swift-format 자동 수정
scripts/test.sh                      # 시뮬레이터 단위 테스트 전체
scripts/test.sh ManyakCommonTests    # 한 테스트 타깃만
scripts/build.sh                     # 시뮬레이터용 Debug 빌드(ad-hoc 서명)
scripts/test-app.sh                  # 앱 호스트 테스트(App/ManyakAppTests). StoreKitTest로 로컬 StoreKit 구성 파일의 결제를 돌림
scripts/verify.sh                    # PR 전 전체 검증. 린트, 전체 단위 테스트, 앱 빌드, 앱 호스트 테스트. pre-push 훅도 이것을 돌림
scripts/import-android-icons.py      # Android 아이콘 리소스를 Asset Catalog로 변환(사용법은 파일 머리말)
```

- 포맷 규칙은 swift-format(`.swift-format`), 코드 스멜은 SwiftLint(`.swiftlint.yml`)가 봅니다. 앱 타깃의 빌드 단계가 `scripts/lint.sh`를 실행하므로 위반이 있으면 Xcode 빌드와 `scripts/build.sh`도 실패합니다.
- SwiftLint는 0.65.1로 고정하고 `scripts/swiftlint.sh`가 GitHub 릴리스 바이너리를 받아 SHA-256을 확인해 씁니다(로컬과 Xcode Cloud 공통, brew 설치 불필요). 버전을 올릴 때는 그 스크립트의 버전과 체크섬을 함께 바꾸고 `scripts/verify.sh`를 통과시킵니다. swift-format은 Xcode에 들어 있습니다.
- 시뮬레이터는 사용할 수 있는 첫 iPhone을 씁니다. `MANYAK_SIMULATOR="iPhone 18 Pro" scripts/test.sh`처럼 기기를 지정할 수 있습니다.
- 제공자와 분석 키는 `Config/Secrets.xcconfig`에서 읽습니다. `cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig` 후 채우고, 값이 없어도 빌드는 되며 해당 기능만 실행할 때 실패합니다.
- 서버 주소는 구성별 빌드 설정 `MANYAK_BASE_URL`입니다. Debug는 dev 서버(`https://dev-api.manyak.app/api/v1/`)가 기본이고 `Config/Local.xcconfig`로 덮어쓰며, Release는 운영 서버(`https://api.manyak.app/api/v1/`) 고정입니다.
- 마케팅 버전은 `Config/Shared.xcconfig`의 `MARKETING_VERSION` 한 곳에서 바꿉니다. 출시 빌드의 빌드 번호는 Xcode Cloud 빌드 번호이고 `CURRENT_PROJECT_VERSION`은 로컬 빌드용이라 올리지 않습니다.
- 실기기 실행에 필요한 서명 팀은 `Config/Local.xcconfig`의 `DEVELOPMENT_TEAM`에 둡니다. 출시 빌드의 Archive, 서명과 TestFlight 업로드는 Xcode Cloud가 `main` 변경마다 합니다(하네스 I-193). Xcode Cloud에서는 `App/ci_scripts/ci_post_clone.sh`가 워크플로 환경 변수로 `Local.xcconfig`와 `Secrets.xcconfig`를 만들고 Release 값 네 개나 서명 팀이 비면 빌드를 멈춥니다. Xcode Cloud 워크플로는 Xcode 27.2를 고릅니다. 다르면 `ci_post_clone.sh`가 멈춥니다(swift-format이 Xcode에 들어 있어 로컬과 검사 결과를 맞춥니다).

## 검증

- PR 검증 CI는 두지 않습니다(Xcode Cloud는 `main`의 출시 빌드만 만듭니다). 자동 검증은 로컬 `scripts/verify.sh`(린트, 전체 단위 테스트, 앱 빌드, 앱 호스트 테스트) 하나입니다. 이유는 하네스 platform iOS 결정 I-184에 있습니다.
- 커밋 전에는 `scripts/lint.sh`와 바꾼 타깃의 `scripts/test.sh <타깃>Tests`를 돌립니다. **PR을 올리기 전과 PR에 코드를 push하기 전에는 `scripts/verify.sh`를 돌려 통과시키고 출력을 PR 본문 검증 절에 남깁니다.** 머지는 그 기록이 PR의 끝 커밋에 대한 것인지 확인한 뒤에만 합니다.
- `.githooks/pre-push` 훅이 push 전 관문입니다. push하려는 커밋이 문서와 스킬만 바꿨으면 통과시키고, `scripts/verify.sh` 통과 기록이 없으면 그 자리에서 돌려 실패하면 push를 막습니다. 클론마다 한 번 `git config core.hooksPath .githooks`로 켭니다. `git push --no-verify`로 훅을 건너뛰지 않습니다. 건너뛰어야 하면 사용자에게 이유를 알리고 확인받습니다.
- 단위 테스트는 Swift Testing, UI 테스트는 XCUITest로 씁니다. XCUITest는 로컬에서만 돌립니다.
- PR 전 리뷰: `create-pr` 스킬이 PR을 만들기 전에 pr-review 스킬(Claude Code는 `pr-reviewer` 서브에이전트)로 diff를 리뷰하고, UI를 바꿨으면 ui-review 스킬(`ui-reviewer`)로 시뮬레이터 화면을 검사합니다. 남은 지적은 PR 본문 "리뷰 참고"에, 화면 검사 결과는 화면 절에 남깁니다.
- UI 동작에 대한 주장은 ui-review 스킬 절차로 시뮬레이터에서 확인합니다. 확인하지 못했으면 코드로만 판단했다고 밝힙니다. 시뮬레이터 결과를 실기기 통과로 표시하지 않습니다.
