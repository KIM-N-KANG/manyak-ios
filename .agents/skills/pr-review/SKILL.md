---
name: pr-review
description: manyak-ios의 변경을 PR 전에 코드 리뷰해 달라는 요청에 사용합니다. 예를 들어 "PR 올리기 전에 리뷰해줘", "코드 리뷰해줘", "보안 점검해줘"에 적용합니다. diff를 읽어 정확성 버그, 보안과 개인정보, 프로젝트 규칙, 계층과 허용 의존, 동시성 격리, 테스트와 하네스 문서 동기화를 점검하고 PR 본문에 넣을 보고서를 만듭니다. 시뮬레이터에서 화면을 실행해 보는 검사는 ui-review 스킬이 맡습니다. 코드는 고치지 않고 보고만 합니다.
---

# PR 전 코드 리뷰 (manyak-ios)

diff를 읽는 리뷰입니다. 시뮬레이터에서 화면을 띄워 보는 검사는 ui-review 스킬이 맡고, 머지를 막는 관문은 PR CI의 전체 `scripts/test.sh`입니다. CI는 린트와 앱 타깃 빌드를 돌리지 않으며 이 둘은 커밋 전 로컬 검증(`scripts/lint.sh`, `scripts/build.sh`)이 맡습니다. swift-format, SwiftLint와 컴파일러(선언하지 않은 타깃의 import, 엄격한 동시성 검사)가 잡는 문제는 다시 지적하지 않습니다. 다만 Core나 Feature 타깃의 public 선언을 바꿨는데 `App/Manyak/`의 사용처가 그대로면 앱 빌드를 확인했는지 묻습니다.

## 원칙

- 보고만 합니다. 코드 수정은 사용자가 보고서를 보고 요청한 뒤 합니다.
- 근거 없는 추측은 문제로 올리지 않습니다. 실패하는 입력이나 상태, 코드 위치(`파일:줄`)를 댈 수 있는 것만 문제로 쓰고, 확신이 낮으면 "확인 필요"로 따로 둡니다.
- 바뀐 줄과 그 줄이 영향을 주는 코드만 봅니다. 기존 코드의 문제는 이번 변경이 악화시킨 경우에만 올리고, 나머지는 "기존 문제"로 짧게 적습니다.

## 1. 범위 정하기

- PR 전 브랜치는 `git fetch origin dev` 뒤 `git diff origin/dev...HEAD`와 커밋하지 않은 변경(`git diff`, `git status --short`)을 읽습니다. 특정 커밋은 `git show <sha>`, 이미 올린 PR은 `gh pr diff <번호>`로 읽습니다. 통계나 파일 목록만 보고 판단하지 않습니다.
- `App/Manyak.xcodeproj` 안의 파일과 `Package.resolved`는 Xcode가 쓰는 파일이라 줄 단위로 리뷰하지 않고, 바뀐 이유(타깃 의존, 빌드 설정, 라이브러리 버전)만 확인합니다. 읽을 때 `':!App/Manyak.xcodeproj'`처럼 빼고 봅니다.
- 브랜치 이름의 Jira 키로 작업 목적을 확인합니다. PR이 있으면 `gh pr view <번호> --json body`로 본문을 읽습니다. 호출한 쪽이 Jira 설명이나 슬랙 요청 같은 요청 맥락을 넘겨주면 그것을 기준으로 삼습니다.
- 요청받은 그대로 구현한 동작은 문제로 올리지 않습니다. 요청 자체에 위험이 있어 보이면 "확인 필요"에 요청 내용과 함께 적습니다.

## 2. 일반 리뷰

- Skill 도구에 `code-review`가 있으면 effort `medium`으로 실행합니다. 인자는 PR 전이면 `medium`(현재 diff), PR이 있으면 `medium <PR 번호>`입니다. `max`와 `ultra`는 사용자가 요청할 때만 씁니다. 영어로 돌아온 지적은 한국어로 옮기고 아래 점검과 겹치면 하나로 합칩니다. 없으면 정확성 항목을 직접 봅니다.
- 내장 `security-review`는 부르지 않습니다. 인자 없이 현재 브랜치 전체 diff를 대상으로 삼고 하위 에이전트를 띄우는 절차라 범위와 도구가 맞지 않습니다. 보안은 3번을 직접 봅니다. 사용자가 원하면 메인 세션에서 `/security-review`를 따로 실행할 수 있다고 보고서에 적습니다.
- 정확성: 조건 분기와 경계값, `Task` 취소와 경쟁 상태(연타, 응답 순서 역전), `CancellationError`와 `URLError` 취소를 일반 실패로 삼키는 곳, Store가 시작한 `Task`를 화면 이탈에서 취소하는지, 실패와 빈 응답 처리, 로딩과 오류 상태 누락
- 동시성 격리: `@MainActor`와 액터 경계를 `nonisolated(unsafe)`, `@unchecked Sendable`, `@preconcurrency`로 우회한 곳, 액터 안에서 확인과 쓰기 사이에 `await`를 둔 곳(재진입), Store 밖이나 비동기 작업에서 State를 직접 바꾸는 곳
- 이 앱에서 자주 틀리는 곳
  - 회원과 게스트가 같은 화면을 쓰면 세션 분기와 회원 데이터 갱신이 함께 바뀌었는지 봅니다.
  - 목록을 바꾸는 요청 뒤에 그 목록을 쓰는 다른 화면의 상태도 갱신되는지 봅니다.
  - 백그라운드 전환에서 스트림을 끊고 포그라운드 복귀에서 서버 상태로 복구하는지, 백그라운드에서 실행이 이어진다고 가정하지 않는지 봅니다.

## 3. 보안과 개인정보

- 토큰과 세션: `ManyakAuth`의 Keychain 저장과 재발급, `ManyakNetwork`의 인증 헤더와 재전송. Keychain 밖 저장, 로그 출력, 동시 재발급, 만료 뒤 처리, `SessionGate` 세대 확인 없이 회원 데이터를 쓰는 곳
- 외부 진입: URL 스킴과 앱 열기 링크, 푸시 진입을 `ManyakNavigation`이 해석하는지, 받은 값을 검증 없이 라우트나 요청으로 넘기는 곳, 제공자 로그인 복귀 URL을 앱 열기 진입으로 해석하는 곳. 기준은 하네스 `docs/ui/IOS/4-4-EXECUTION.md`입니다.
- 권한: 새 권한 요청과 `Info.plist` 사용 목적 문구, 사용 이유 신고가 필요한 API를 새로 쓰면 개인정보 매니페스트(`PrivacyInfo.xcprivacy`) 점검 대상임을 알립니다.
- 분석과 모니터링: Amplitude와 Crashlytics(`ManyakAnalytics`), 로그로 사용자 입력 원문이나 개인정보를 보내지 않는지. 기준은 하네스 `docs/reference/ANALYTICS.md`의 "7 개인정보와 원문 수집 원칙"입니다.
- 로그아웃, 탈퇴, 계정 전환: 새로 회원 데이터를 저장하는 곳이 `UserScopedStore`를 따르고 앱 타깃의 등록 배열에 있는지(session-data-cleanup 스킬 기준)
- 비밀값과 로컬 파일: `Config/Secrets.xcconfig`, `Config/Local.xcconfig`, 서명 자료(`*.p8`, `*.p12`, `*.mobileprovision`, `*.cer`), 실제 키가 커밋에 섞이지 않았는지. 로컬 주소용 App Transport Security 예외가 Release에 들어가지 않는지

## 4. 프로젝트 규칙

하네스 `docs/platform/CLIENT/IOS/`와 AGENTS.md 규칙 중 정적 검사로 막지 못하는 것을 봅니다.

- 디자인 토큰: 색, 타이포그래피, 간격, 모서리, 크기, 모션을 `ManyakTheme` 접근자(`ManyakDesignSystem`) 대신 원시 색, 숫자 리터럴, SwiftUI 기본 글꼴과 색으로 직접 쓴 곳
- 문구: 화면 코드의 하드코딩 문자열, 소유 타깃이 아닌 String Catalog(`.xcstrings`)에 둔 문구, 패키지 타깃에서 `Bundle.module` 없이 읽는 곳
- MVI: 화면 Store가 `ManyakCommon`의 `MviStore` 기반을 쓰는지, `reduce`가 순수 함수인지(부수효과, 시간, 난수 없음), 일회성 출력이 State가 아니라 Effect인지, 화면이 Store를 `@State`로 한 번만 만들고 Effect를 `.task` 하나에서만 수집하는지
- 내비게이션: 라우트 값이 `ManyakNavigation`에만 있는지, 기능 화면이 이동 콜백만 받고 경로는 앱 타깃 라우터만 바꾸는지
- 오류: `ManyakCommon`의 `DomainError`로 올리고 문구는 `ManyakCommon` 한 곳에서 붙이는지
- 계층과 의존: `Entity`, `Domain`, `Data`, `Presentation` 폴더 사이 참조와 `Package.swift`의 의존 선언이 하네스 `1-COMPONENT-ARCHITECTURE.md`의 1-2, 1-3과 같은지. 컴파일러가 막지 않는 폴더 규칙은 이 리뷰가 유일한 확인입니다. 서드파티 SDK 타입을 소유 타깃 밖으로 공개한 곳, `ManyakTesting`을 프로덕션 의존으로 쓴 곳도 봅니다.
- 조립: 의존성 주입 라이브러리, 전역 싱글턴, 서비스 로케이터를 더한 곳. 앱 수명 객체는 앱 타깃의 조립 객체가 만들어 생성자로 넘깁니다.
- 타깃: 두 번째 사용처 전에 `ManyakDesignSystem`으로 올린 컴포넌트, 타깃을 추가, 삭제, 이름 변경했을 때 `Package.swift`, 소스 폴더, `Tests/<타깃>Tests`와 필요한 경우 `App/Manyak.xcodeproj`가 함께 바뀌었는지
- 저장 호환: UserDefaults suite 이름과 키, 데이터베이스 파일 이름, Keychain 항목 식별자, 번들 ID와 URL 스킴을 구조 변경을 이유로 바꾸지 않았는지. 제작 데이터베이스의 테이블이나 열을 바꿨으면 grdb-migration 스킬 기준으로 봅니다.
- 배포 대상: iOS 27 전용 API를 가용성 분기로 감싸서 쓴 곳
- SwiftUI: 뷰 본문에서 요청이나 상태 변경을 직접 실행하는 곳, 안정된 식별자 없는 목록(swiftui-development 스킬 기준). import나 이름만 바뀌었으면 건너뛰고 그 사실을 적습니다.

## 5. 테스트와 하네스 문서

- `reduce`, 순수 로직, 데이터 변환을 바꿨으면 `Tests/<타깃>Tests`에 Swift Testing 테스트가 있거나 바뀌었는지 봅니다. 두 타깃 이상이 같은 동작으로 쓰는 Fake는 `ManyakTesting`, 한 타깃만 쓰는 Fake는 그 테스트 타깃에 있는지 봅니다.
- 동작 변경은 하네스 문서도 같은 작업에서 갱신합니다. 화면과 기능은 `../knk-harness/docs/spec/<도메인>/CLIENT/`(공통과 `IOS/`), 앱 셸은 `docs/ui/IOS/`, 공통 기술 규칙은 `docs/platform/CLIENT/IOS/`에서 시작합니다. 갱신 대상이 없다고 판단하면 이유를 적습니다.
- 같은 Jira 키의 하네스 브랜치는 `git -C ../knk-harness branch -a --list '*KNK-<번호>*'`와 `git -C ../knk-harness worktree list`로 찾고, 있으면 그 diff와 대조합니다.
- 백엔드, AI, 웹, Android 소유 문서와 계약에 걸리는 변경은 고칠 대상이 아니라 알릴 대상으로 적습니다. API 필드와 상태 코드는 하네스가 아니라 dev Swagger나 `../manyak-server` 코드로 확인합니다.

## 6. 보고

```markdown
## PR 리뷰 결과

- 대상: 기준(`origin/dev`) 또는 대상 커밋과 PR, 커밋 수, 바뀐 파일 수, 커밋하지 않은 변경 포함 여부, 실행한 단계
- 문제: 심각도별로 위치(`파일:줄`), 근거(실패하는 입력이나 상태), 제안
  - 높음: 머지 전에 고쳐야 함(버그, 보안, 개인정보, 계약 위반, 데이터 손실)
  - 보통: 이번 PR에서 고치는 게 좋음(규칙 위반, 테스트 누락, 문서 미갱신)
  - 낮음: 선택(개선 제안)
- 확인 필요: 확신이 낮거나 다른 팀 확인이 필요한 것
- 기존 문제: 이번 변경과 무관하게 발견한 것
- 확인하지 못한 것: 건너뛴 단계와 이유
```

- 문제가 없으면 무엇을 확인했는지만 짧게 적습니다. 확인하지 않은 항목을 통과로 쓰지 않습니다.
- PR 본문의 "리뷰 참고"에는 남은 문제와 확인 필요 항목만 옮깁니다.
