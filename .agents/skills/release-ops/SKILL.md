---
name: release-ops
description: iOS 환경 분리, CI, 서명, 버전, TestFlight와 App Store 출시, 단계적 출시와 중단을 설계하거나 실제 출시를 준비할 때 사용합니다. 일반 기능, API, UI 변경에는 적용하지 않습니다.
---

# 빌드, 배포, 운영

## 경계

하네스의 `docs/platform/CLIENT/IOS/5-DEPLOYMENT.md`, `AGENTS.md`, 실제 `Config/*.xcconfig`와 `.github/workflows/ios-ci.yml`을 먼저 읽습니다. 서명, Archive, App Store Connect 업로드와 심사 제출은 릴리스 담당자가 자기 Mac에서 직접 합니다. 에이전트는 준비와 점검만 하고, 원격 설정이나 스토어 변경 같은 외부 작업은 사용자가 명시적으로 요청한 범위에서만 수행합니다.

## 환경과 비밀

- 환경은 Debug와 Release 두 구성으로 나뉩니다. 서버 주소, 평문 통신 예외, Crashlytics 수집의 구성별 값은 하네스 5-1을 따릅니다.
- 제공자와 분석 키는 커밋하지 않는 `Config/Secrets.xcconfig`에서만 주입하고 저장소에는 예시 파일만 둡니다. 로컬 덮어쓰기는 `Config/Local.xcconfig`에 둡니다.
- 비밀값이 비어도 빌드는 성공하고 해당 기능만 실행 시 실패합니다. 그래서 Archive 전에 Release 값 네 개가 채워졌는지 사람이 확인해야 합니다.
- 키 값, 서명 자료(`*.p8`, `*.p12`, `*.mobileprovision`, `*.cer`)와 심사 계정의 자격 증명을 저장소, 문서, PR에 넣지 않습니다.

## CI

- PR CI는 깨끗한 체크아웃의 린트와 패키지 전체 컴파일입니다. 비밀값 없이 돌며 문서와 에이전트 스킬만 바꾼 PR에서는 돌지 않습니다. 테스트 실행과 앱 빌드는 CI가 보지 않으므로 릴리스 전에 `scripts/verify.sh`를 로컬에서 통과시킵니다. `main` push에서는 CI가 돌지 않습니다.
- XCUITest, Release Archive, 서명과 업로드는 CI에 두지 않습니다. CI에 인증서, 프로비저닝 프로파일, App Store Connect 키를 넣는 변경은 하네스 결정 없이 하지 않습니다.
- 테스트 실행은 로컬, 깨끗한 체크아웃의 린트와 컴파일은 CI가 맡습니다. CI에 테스트 실행이나 앱 빌드를 다시 넣는 변경은 하네스 결정 없이 하지 않습니다.

## 버전과 서명

- 버전은 `Config/Shared.xcconfig`의 `MARKETING_VERSION`과 `CURRENT_PROJECT_VERSION` 한 곳에서만 바꿉니다.
- 마케팅 버전은 버그 수정이면 patch, 기능 추가면 minor를 올립니다. 빌드 번호는 App Store Connect에 올릴 때마다 1 올리고 재사용하지 않습니다. 심사 반려 뒤 같은 내용을 다시 올릴 때도 올립니다.
- 서명은 Xcode 자동 서명입니다. 인증서와 프로파일을 따로 보관하거나 저장소에 두지 않습니다.
- 번들 ID `app.manyak`과 URL 스킴은 바꾸지 않습니다.

## 호환성과 대응

- 서버는 지원 중인 구버전 앱의 요청 계약을 유지합니다. 위험한 API 변경은 새 계약과 유지 기간을 정합니다.
- 저장 식별자(UserDefaults suite와 키, 데이터베이스 파일 이름, Keychain 항목)는 출시 사이에 바꾸지 않습니다. 스키마 변경은 grdb-migration 스킬을 따릅니다.
- 단계적 출시는 두 번째 버전부터 쓸 수 있습니다. 관찰 지표와 중단 기준은 하네스 `docs/operations/DEPLOYMENT.md`의 9-4를 출시 전에 확인합니다.
- 기능 플래그와 강제 업데이트는 명세에 정한 것이 없으면 새로 만들지 않고 사용자에게 확인합니다.

## 릴리스 점검

실제 출시 준비에서만 다음을 확인합니다.

- `release/v{버전}` 브랜치가 `origin/dev`에서 나왔고 버전 두 값만 커밋했는지, 같은 브랜치로 `main` 릴리스 PR과 `dev` 버전 동기화 PR을 냈는지
- Archive를 `main` 병합 커밋에서 Release로 만드는지
- Release의 서버 주소, 제공자와 분석 키 네 개, Crashlytics 수집
- 로컬 주소용 평문 통신 예외와 개발용 기능, 민감 로그가 Release에 없는지
- 업로드한 빌드의 dSYM이 Crashlytics에 올라갔는지
- TestFlight 내부 테스터의 실기기 검수(로그인과 핵심 흐름). 시뮬레이터 결과로 대신하지 않습니다.
- 첫 제출 전이면 앱 개인정보 라벨, 개인정보 매니페스트(`PrivacyInfo.xcprivacy`), 심사 전용 계정의 로그인 확인

실제 릴리스 절차와 확인 순서는 하네스 `docs/platform/CLIENT/IOS/5-DEPLOYMENT.md`의 5-4 출시와 `docs/operations/DEPLOYMENT.md`의 7-4 iOS 앱 릴리스를 따릅니다. 프로젝트 공통 결정이 바뀔 때만 `AGENTS.md`를 갱신합니다.
