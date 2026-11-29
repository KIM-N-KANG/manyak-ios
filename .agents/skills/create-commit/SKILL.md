---
name: create-commit
description: 로컬 변경사항을 팀 규칙에 맞춰 커밋해 달라는 요청에 사용합니다. 예를 들어 "커밋해줘", "이거 나눠서 커밋해줘"에 적용합니다. 하네스 공통 create-commit 스킬로 연결하고 이 저장소의 제목 형식과 필수 검증을 더합니다. 커밋 메시지 제안이나 검토만 요청하면 Git 상태를 바꾸지 않습니다.
---

# 커밋 생성 (하네스 공통 스킬 연결)

하네스 공통 스킬 `../knk-harness/.agents/skills/create-commit/SKILL.md`를 읽고 그 절차를 그대로 따릅니다. 원본 안의 상대 경로는 이 파일이 아니라 `../knk-harness/.agents/skills/create-commit/` 기준으로 해석합니다. 이 저장소에서 더하거나 원본보다 우선하는 것은 아래뿐입니다.

## 메시지

- 제목은 `[KNK-번호] 태그: 제목`이고 **명사형으로 끝냅니다**("~ 구현", "~ 추가", "~ 교체"). "~한다", "~함" 같은 서술형은 쓰지 않습니다. 이 규칙이 원본의 제목 설명보다 우선합니다.
- `Co-Authored-By: Claude`, "Generated with Claude Code" 같은 귀속 문구를 넣지 않습니다.
- 같은 작업의 반복 조정(크기, 색, 자산 교체)은 커밋을 쪼개지 않고 확정된 최종 상태로 하나만 남깁니다. 값을 바꿔 보는 중이면 커밋을 미룹니다.

## 필수 검증

원본 5번이 말하는 프로젝트 필수 검증은 아래입니다.

- 코드를 바꿨으면 `scripts/lint.sh`를 실행합니다. CI는 린트와 앱 빌드를 돌리지 않으므로 이 검증을 건너뛰지 않습니다. swift-format 위반은 `scripts/format.sh`로 고친 뒤 diff를 다시 읽습니다.
- 코드를 바꾼 타깃마다 `scripts/test.sh <타깃>Tests`를 실행합니다(예: `scripts/test.sh ManyakCommonTests`). 앱 타깃(`App/Manyak/`)을 바꿨거나 Core나 Feature 타깃에서 앱 타깃이 쓰는 public 선언(이니셜라이저, 함수 시그니처, 타입 이름)을 바꿨으면 `scripts/build.sh`로 빌드를 확인합니다. CI의 테스트 빌드는 앱 타깃을 컴파일하지 않습니다.
- `Package.swift`, `App/Manyak.xcodeproj`의 빌드 설정, `Config/*.xcconfig`처럼 공통 빌드 구성을 바꿨어도 위 기준대로 바꾼 타깃의 테스트만 돌리고, 앱 빌드에 영향이 있으면 `scripts/build.sh`로 확인합니다. 인자 없는 전체 `scripts/test.sh`는 사용자가 요청했을 때만 돌리고, 전체 테스트는 PR CI가 맡습니다.
- 타깃을 추가, 삭제, 이름 변경했으면 `Package.swift`의 타깃과 의존 선언, `Core/` 또는 `Feature/`의 소스 폴더, `Tests/<타깃>Tests`가 같은 커밋에 있는지 봅니다. 앱이 새 제품에 의존하게 됐으면 `App/Manyak.xcodeproj`의 변경도 같은 커밋에 넣습니다. `App/Manyak/`은 Xcode의 폴더 동기화 그룹이라 파일을 더해도 프로젝트 파일은 바뀌지 않습니다.
- 문서와 스킬만 바꿨으면 스크립트를 돌리지 않고 경로와 링크를 확인합니다.

## stage

- `git add -A` 대신 `git add -- <경로>`로 검토한 파일만 stage합니다. `git rm`으로 지운 경로가 섞이면 `git add -A -- <경로>`를 쓰고, 커밋 전에 `git diff --cached --stat`으로 빠진 파일이 없는지 확인합니다.
- 사용자가 Xcode에서 같은 파일을 고치고 있을 수 있으므로 stage 직전에 diff를 다시 읽습니다. Xcode가 바꾼 `App/Manyak.xcodeproj` 안의 파일과 `Package.resolved`는 요청 범위가 아니면 stage하지 않습니다.
- push는 사용자가 요청했을 때만 합니다.

하네스 경로가 없으면 하네스 위치를 확인하고, 찾지 못하면 사용자에게 알립니다.
