---
name: release-ops
description: iOS 환경 분리, 검증, 서명, 버전, TestFlight와 App Store 출시, 단계적 출시와 중단을 설계하거나 실제 출시를 준비할 때 사용합니다. 일반 기능, API, UI 변경에는 적용하지 않습니다.
---

# 빌드, 배포, 운영

## 경계

하네스의 `docs/platform/CLIENT/IOS/5-DEPLOYMENT.md`, `AGENTS.md`, 실제 `Config/*.xcconfig`, `App/ci_scripts/ci_post_clone.sh`와 `scripts/verify.sh`를 먼저 읽습니다. 출시 빌드의 Archive, 서명과 TestFlight 내부 테스트 업로드는 Xcode Cloud가 `main` 변경마다 합니다(하네스 I-193). Xcode Cloud 워크플로와 환경 변수 등록, 외부 테스터 배포와 심사 제출은 Apple Developer 계정 소유자가 합니다. 에이전트는 준비와 점검만 하고, 원격 설정이나 스토어 변경 같은 외부 작업은 사용자가 명시적으로 요청한 범위에서만 수행합니다.

## 환경과 비밀

- 환경은 Debug와 Release 두 구성으로 나뉩니다. 서버 주소, 평문 통신 예외, Crashlytics 수집의 구성별 값은 하네스 5-1을 따릅니다.
- 제공자와 분석 키는 커밋하지 않는 `Config/Secrets.xcconfig`에서만 주입하고 저장소에는 예시 파일만 둡니다. 로컬 덮어쓰기는 `Config/Local.xcconfig`에 둡니다.
- 로컬에서는 비밀값이 비어도 빌드는 성공하고 해당 기능만 실행 시 실패합니다. Xcode Cloud에서는 `ci_post_clone.sh`가 워크플로 환경 변수로 `Local.xcconfig`(서명 팀, 빌드 번호)와 `Secrets.xcconfig`를 만들고, Release 값 네 개나 서명 팀이 비면 빌드를 멈춥니다. 값에 `//`가 들어가면 스크립트가 `/$()/`로 바꿔 적습니다.
- 환경 변수 이름을 바꾸거나 더하면 스크립트, 예시 파일과 Xcode Cloud 워크플로 등록을 함께 바꿉니다. 등록은 계정 소유자에게 요청합니다.
- Release 기기 빌드의 Firebase 설정 파일 요구와 dSYM 업로드 단계(`scripts/upload-crashlytics-symbols.sh`)는 하네스 I-188을 따릅니다. 하네스 결정 없이 이 단계를 경고로 낮추거나 빼지 않습니다.
- 키 값, 서명 자료(`*.p8`, `*.p12`, `*.mobileprovision`, `*.cer`)와 심사 계정의 자격 증명을 저장소, 문서, PR에 넣지 않습니다.

## 검증

- 이 저장소에는 PR 검증 CI가 없습니다. 릴리스 브랜치의 끝 커밋에서 `scripts/verify.sh`(린트, 전체 단위 테스트, 시뮬레이터용 Debug 빌드)를 통과시키고 출력을 릴리스 PR에 남깁니다.
- XCUITest는 로컬에서 사람이 돌립니다. Release Archive, 서명과 업로드는 Xcode Cloud가 하며 서명은 Apple 관리 클라우드 서명입니다. 인증서, 프로비저닝 프로파일, App Store Connect 키를 저장소, 문서나 다른 실행 환경에 넣는 변경은 하네스 결정 없이 하지 않습니다.
- 빌드 단계의 SwiftLint는 0.65.1로 고정한 GitHub 릴리스 바이너리를 `scripts/swiftlint.sh`가 받아 SHA-256을 확인해 씁니다. 로컬과 Xcode Cloud가 같은 버전이고 `ci_post_clone.sh`가 미리 받아 둡니다. SwiftLint 버전은 이 스크립트에서만 바꿉니다. Xcode Cloud 워크플로는 Xcode 27.2를 고릅니다. 다르면 `ci_post_clone.sh`가 멈춥니다(swift-format이 Xcode에 들어 있기 때문입니다). Xcode 버전을 올릴 때는 워크플로 설정과 스크립트의 `XCODE_VERSION`을 함께 바꿉니다. 빌드 단계를 더하거나 도구를 바꾸면 Xcode Cloud에서도 돌아가는지 확인합니다.
- PR 검증 CI를 다시 두는 변경은 하네스 결정 없이 하지 않습니다.

## 버전과 서명

- 마케팅 버전은 `Config/Shared.xcconfig`의 `MARKETING_VERSION` 한 곳에서만 바꿉니다. 버그 수정이면 patch, 기능 추가면 minor를 올립니다.
- 빌드 번호는 Xcode Cloud 빌드 번호(`CI_BUILD_NUMBER`)입니다. Xcode Cloud가 업로드할 때 이 번호를 쓰고 `ci_post_clone.sh`가 Archive의 빌드 번호도 같게 맞춥니다. `CURRENT_PROJECT_VERSION`은 로컬 빌드용이라 올리지 않습니다. 심사 반려나 검수 실패 뒤에는 수정이 `main`에 들어가면 새 번호로 올라갑니다.
- 첫 Xcode Cloud 빌드 전에는 App Store Connect의 Xcode Cloud 설정에서 다음 빌드 번호가 이미 올린 빌드보다 큰지 확인합니다.
- 서명은 Xcode Cloud의 클라우드 서명입니다. 인증서와 프로파일을 따로 보관하거나 저장소에 두지 않습니다.
- 번들 ID `app.manyak`과 URL 스킴은 바꾸지 않습니다.
- 수출 규정 키 `ITSAppUsesNonExemptEncryption`의 값과 다시 판단할 계기는 하네스 I-189를 따릅니다. 암호화를 쓰는 코드나 SDK를 더하는 변경에서는 그 계기에 해당하는지 확인합니다.

## 호환성과 대응

- 서버는 지원 중인 구버전 앱의 요청 계약을 유지합니다. 위험한 API 변경은 새 계약과 유지 기간을 정합니다.
- 저장 식별자(UserDefaults suite와 키, 데이터베이스 파일 이름, Keychain 항목)는 출시 사이에 바꾸지 않습니다. 스키마 변경은 grdb-migration 스킬을 따릅니다.
- 단계적 출시는 두 번째 버전부터 쓸 수 있습니다. 관찰 지표와 중단 기준은 하네스 `docs/operations/DEPLOYMENT.md`의 9-4를 출시 전에 확인합니다.
- 기능 플래그와 강제 업데이트는 명세에 정한 것이 없으면 새로 만들지 않고 사용자에게 확인합니다.

## 릴리스 점검

실제 출시 준비에서만 다음을 확인합니다.

- `release/v{버전}` 브랜치가 `origin/dev`에서 나왔고 마케팅 버전만 커밋했는지, 같은 브랜치로 `main` 릴리스 PR과 `dev` 버전 동기화 PR을 냈는지
- `main` 병합 커밋에서 Xcode Cloud 빌드가 성공해 TestFlight 내부 테스트에 올라갔는지. 실패했으면 Xcode Cloud 로그에서 원인을 봅니다(환경 변수 누락은 `ci_post_clone.sh`가 이름을 출력합니다)
- Release의 서버 주소, 제공자와 분석 키 네 개(Xcode Cloud 환경 변수), Crashlytics 수집
- 커밋된 `GoogleService-Info.plist`와 앱 아이콘(`AppIcon`의 1024px 불투명 원본). 아이콘이 비어 있으면 업로드 검증에서 거절됩니다
- 로컬 주소용 평문 통신 예외와 개발용 기능, 민감 로그가 Release에 없는지
- Xcode Cloud 빌드 로그의 dSYM 업로드 단계가 성공했고 업로드한 빌드의 dSYM이 Crashlytics에 올라갔는지
- TestFlight 내부 테스터의 실기기 검수(로그인과 핵심 흐름). 시뮬레이터 결과로 대신하지 않습니다.
- 첫 제출 전이면 앱 개인정보 라벨, 개인정보 매니페스트(`App/Manyak/PrivacyInfo.xcprivacy`, SDK는 각자 번들의 매니페스트), 심사 전용 계정의 로그인 확인. 수집 데이터를 더하거나 SDK를 바꾸면 앱 매니페스트와 라벨 답을 함께 고칩니다

실제 릴리스 절차와 확인 순서는 하네스 `docs/platform/CLIENT/IOS/5-DEPLOYMENT.md`의 5-4 출시와 `docs/operations/DEPLOYMENT.md`의 7-4 iOS 앱 릴리스를 따릅니다. 프로젝트 공통 결정이 바뀔 때만 `AGENTS.md`를 갱신합니다.
