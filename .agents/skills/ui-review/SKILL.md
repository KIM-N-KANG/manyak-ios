---
name: ui-review
description: manyak-ios의 화면 변경을 PR 전에 시뮬레이터에서 검사해 달라는 요청에 사용합니다. 예를 들어 "UI 검사해줘", "화면 확인해줘", "PR 전에 화면 점검해줘"에 적용합니다. Debug 빌드를 시뮬레이터에 설치하고 xcrun simctl로 캡처를 받아 라이트와 다크, 큰 글자, 접근성, 백그라운드 복귀 뒤 상태, 크래시를 확인한 뒤 보고서를 만듭니다. diff를 읽는 코드 리뷰는 pr-review 스킬이 맡습니다. 코드는 고치지 않고 보고만 합니다.
---

# UI 검사 (manyak-ios)

PR 전 화면 검사입니다. 시뮬레이터에서 화면을 실행해서 보는 것만 맡고, 코드 규칙과 계층 같은 diff 리뷰는 pr-review 스킬이 맡습니다. 결과는 사람이 판단할 보고서이고, 머지를 막는 관문은 PR 전 로컬 `scripts/verify.sh`입니다. 시뮬레이터 결과를 실기기 통과로 쓰지 않습니다.

## 원칙

- 보고만 합니다. 코드 수정은 사용자가 보고서를 보고 요청한 뒤 합니다.
- 설치, 실행, 캡처, 모양과 글자 크기 전환은 `xcrun simctl`로 합니다. `simctl`에는 화면을 누르는 명령과 접근성 계층을 내보내는 명령이 없습니다. 개인 환경에 Xcode 제공 스킬이나 시뮬레이터 조작 도구가 있으면 화면 이동과 접근성 계층 확인에 보조로 쓰고, 없으면 그 부분을 확인하지 못한 것으로 적고 끝까지 진행합니다.
- 캡처와 덤프는 `build/ui-review/<브랜치 또는 키>/`(gitignore)에만 남기고 커밋하지 않습니다.
- 시뮬레이터는 사용자와 함께 쓰는 기기입니다. 로그인 상태와 앱 데이터를 지우지 않습니다. `xcrun simctl uninstall`, `erase`, `privacy ... reset`, `keychain ... reset`은 쓰지 않습니다. 소셜 로그인을 직접 하지 않으며, 로그아웃 상태면 회원 화면은 확인하지 못했다고 보고합니다.
- 바꾼 시뮬레이터 설정(모양, 글자 크기)은 끝나기 전에 처음 값으로 되돌립니다. 시작할 때 처음 값을 적어 둡니다.

## 1. 대상 정하기

- `git diff --name-only origin/dev...HEAD`와 `git status --short`로 바뀐 파일을 모읍니다. `Feature/<타깃>`의 `Presentation`과 리소스(String Catalog, Asset Catalog)를 화면 단위로 묶습니다.
- 여러 화면이 함께 쓰는 코드(`Core/ManyakDesignSystem`, `App/Manyak/`의 셸, 라우터와 테마, `Core/ManyakCommon`의 공용 화면 코드)가 바뀌었으면 핵심 화면도 넣습니다: 홈, 스토리 상세, 채팅방, 제작 탭, 마이.
- 데이터 계층이나 빌드 설정만 바뀌었으면 UI 변경이 아니므로 검사하지 않고 그 이유를 보고합니다.
- 이번 변경이 만든 로딩, 빈 상태, 오류 분기도 대상입니다. 재현에 기기 데이터 조작이 필요하면 방법만 적고, 재현하지 못했으면 확인하지 못한 것으로 둡니다.

## 2. 준비

1. 기기를 확인합니다: `xcrun simctl list devices booted`. 없으면 `xcrun simctl list devices available`에서 iPhone 하나를 골라 `xcrun simctl boot <UDID>`로 켜고 `open -a Simulator`로 창을 엽니다. 켜진 기기가 둘 이상일 수 있으므로 모든 명령에 `booted` 대신 UDID를 씁니다.
2. 처음 값을 적습니다: `xcrun simctl ui <UDID> appearance`, `xcrun simctl ui <UDID> content_size`.
3. 현재 브랜치를 빌드합니다: `scripts/build.sh`. 산출물은 `build/DerivedData/Build/Products/Debug-iphonesimulator/Manyak.app`입니다. 시뮬레이터 빌드는 ad-hoc으로 서명되어 Keychain을 쓰므로 로그인, 시작 판정, 로그아웃 흐름도 이 빌드로 봅니다. 실제 로그인 없이 그 흐름을 재현하는 Debug 실행 인자(`-debugServer`, `-debugSteps`)는 `App/Manyak/DebugServer.swift`와 `DebugAutopilot.swift` 머리말에 있습니다. 답할 사람이 없는 시뮬레이터에서는 `-debugSkipNotificationPermission YES`를 함께 넘겨 메인 셸의 알림 권한 창이 캡처를 가리지 않게 합니다(`App/Manyak/DebugNotificationPermission.swift`). 이미 떠 있는 권한 창은 앱을 꺼도 남으므로 `xcrun simctl shutdown <UDID>`와 `boot <UDID>`로 기기를 다시 켜서 지웁니다.
4. 설치하고 엽니다: `xcrun simctl install <UDID> <Manyak.app 경로>`, `xcrun simctl launch <UDID> app.manyak`. 덮어쓰기 설치라 로그인과 앱 데이터는 유지됩니다. 로그아웃 상태인지 첫 화면 캡처로 확인합니다.

## 3. 살펴보기

- 화면 이동
  - 앱 열기 링크로 갈 수 있는 화면은 `xcrun simctl openurl <UDID> <URL>`로 엽니다. 스킴과 경로는 하네스 `docs/ui/IOS/4-4-EXECUTION.md`의 앱 열기 링크 절을 확인하고 지어내지 않습니다.
  - 그 밖의 화면은 개인 환경의 Xcode 제공 스킬이나 시뮬레이터 조작 도구가 있으면 그것으로 누릅니다. 없으면 사용자에게 대상 화면까지 이동해 달라고 한 번 요청하고, 이동할 수 없던 화면은 확인하지 못한 것으로 적습니다. 좌표를 추측해 누르지 않습니다.
- 캡처는 `xcrun simctl io <UDID> screenshot build/ui-review/<키>/<이름>.png`로 남깁니다. 고해상도라 Read 전에 `sips -Z 800 <파일>`로 줄인 사본을 봅니다.
- 확인 항목
  - 화면 표현: 잘림, 넘침, 겹침, 정렬과 간격, 말줄임, 안전 영역과 키보드에 가려지는 요소, 하단 고정 요소와 스크롤 영역의 경계
  - 다크 모드: `xcrun simctl ui <UDID> appearance dark` 뒤 같은 화면을 다시 찍고 대비와 하드코딩 색을 봅니다. 끝나면 처음 값으로 되돌립니다.
  - 큰 글자: `xcrun simctl ui <UDID> content_size extra-extra-extra-large`와 접근성 크기 `accessibility-extra-extra-extra-large`에서 잘림과 겹침을 봅니다. 전환 뒤에도 같은 화면과 입력 중인 값이 유지되는지 함께 봅니다.
  - 백그라운드 복귀: `xcrun simctl launch <UDID> com.apple.Preferences`로 다른 앱을 앞에 띄운 뒤 `xcrun simctl launch <UDID> app.manyak`으로 돌아와 화면, 입력 중인 값, 열린 시트가 유지되는지와 끊긴 데이터가 서버 상태로 복구되는지 봅니다. 기준은 하네스 `docs/platform/CLIENT/IOS/2-STATE-MANAGEMENT.md`의 2-3입니다.
  - 접근성: 접근성 계층을 볼 도구가 있으면 이름(접근성 레이블) 없는 조작 요소, 44pt보다 작은 터치 대상, 장식인데 낭독되는 요소를 찾습니다. 도구가 없으면 캡처에서 글자 없는 아이콘 버튼과 작은 터치 대상을 골라 4번에서 코드의 접근성 레이블과 크기를 확인하고, 계층은 확인하지 못한 것으로 적습니다.
  - 상호작용: 바뀐 버튼, 시트, 다이얼로그는 조작 도구가 있거나 사용자가 조작해 줄 때만 열고 닫아 봅니다.
  - 크래시와 오류: 검사를 시작한 시각을 적어 두고, 끝난 뒤 `~/Library/Logs/DiagnosticReports/`에서 그 뒤에 생긴 `Manyak`으로 시작하는 보고서를 찾습니다. 앱 오류 로그는 `xcrun simctl spawn <UDID> log show --last 15m --predicate 'process == "Manyak" AND (messageType == error OR messageType == fault)'`로 봅니다.
- 변경 전과 비교는 사용자가 요청했을 때만 합니다. 기본 체크아웃의 HEAD는 옮기지 않습니다.
  1. `git fetch origin dev` 뒤 `git worktree add --detach /tmp/ui-review-base-<키> origin/dev`에서 `scripts/build.sh`로 기준 빌드를 만듭니다. 같은 경로가 남아 있으면 `git worktree list`로 확인하고 `git worktree remove`로 먼저 지웁니다(변경이 남아 거부되면 멈추고 보고). `Config/Secrets.xcconfig`와 `Config/Local.xcconfig`는 기본 체크아웃에 있으면 복사합니다.
  2. `xcrun simctl install <UDID> <기준 Manyak.app>`으로 바꿔 같은 화면을 찍고, 현재 브랜치의 빌드를 다시 설치해 되돌립니다.
  3. 끝나면 `git worktree remove /tmp/ui-review-base-<키>`로 지웁니다. 이 단계에서 데이터베이스가 이전 스키마로 내려가면 앱이 시작하지 못할 수 있으므로, 브랜치가 GRDB 마이그레이션을 더했으면 비교하지 않고 그 이유를 보고합니다.

## 4. 원인 위치 짚기

- 찾은 문제마다 원인이 되는 뷰, 토큰, 리소스를 찾아 `파일:줄`로 적습니다. diff 전체를 규칙대로 훑는 리뷰는 하지 않습니다.
- 고칠 방법을 제안할 때는 swiftui-development 스킬과 하네스 `docs/ui/IOS/3-3-LAYOUT.md`를 참고합니다.

## 5. 정리

- 2번에서 적은 처음 값으로 모양과 글자 크기를 되돌리고(`xcrun simctl ui <UDID> appearance <처음 값>`, `content_size <처음 값>`) 값을 다시 읽어 확인합니다.
- 비교용 worktree를 만들었으면 지웠는지 확인합니다. 직접 켠 시뮬레이터는 켜 둔 채로 둡니다.

## 6. 보고

```markdown
## UI 검사 결과

- 대상: 화면 목록, 기기(시뮬레이터 이름, iOS 버전), 설치한 커밋, 로그인 상태, 실행한 단계(라이트, 다크, 큰 글자, 백그라운드 복귀, 접근성, 비교)
- 문제: 심각도(높음, 보통, 낮음)별로 화면, 증거(캡처 경로, 명령 출력), 원인 위치(`파일:줄`), 제안
- 확인하지 못한 것: 건너뛴 단계와 이유(로그아웃 상태, 이동하지 못한 화면, 접근성 계층 도구 없음, 재현하지 못한 분기, 비교 생략 등)
- 시뮬레이터 설정 복구: 되돌린 값
```

- 문제가 없으면 무엇을 확인했는지만 짧게 적습니다. 확인하지 않은 항목을 통과로 쓰지 않습니다.
- 캡처 경로는 저장소 기준으로 적어 호출한 쪽이 Read로 바로 열 수 있게 합니다.
- PR 본문 화면 절에는 대표 캡처와 확인 결과를 옮깁니다. 이미지 첨부는 create-pr 스킬의 절차를 따릅니다.
