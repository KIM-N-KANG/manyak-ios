#!/bin/sh
# 시뮬레이터에서 로컬 패키지의 단위 테스트를 실행합니다.
#   scripts/test.sh                      전체 테스트
#   scripts/test.sh ManyakCommonTests    한 테스트 타깃만
# 저장소 루트에는 Xcode 프로젝트가 없어 xcodebuild가 Package.swift의 스킴을 씁니다.
# 테스트 빌드는 코드 커버리지 옵션과 작업 디렉터리가 앱 빌드와 달라 같은 DerivedData를 쓰면
# 서로의 산출물을 무효로 만들므로 DerivedData는 나누고 받은 패키지(build/SourcePackages)만 함께 씁니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

# CI가 Package.resolved와 같은 패키지 캐시를 되살렸을 때만 원격 저장소 갱신을 건너뜁니다.
PACKAGE_FLAGS=""
if [ "${MANYAK_SKIP_PACKAGE_UPDATES:-}" = 1 ]; then
    PACKAGE_FLAGS="-skipPackageUpdates"
fi

ONLY=""
for TARGET in "$@"; do
    ONLY="$ONLY -only-testing:$TARGET"
done

# shellcheck disable=SC2086
xcodebuild test \
    -scheme ManyakKit-Package \
    -destination "$DESTINATION" \
    -derivedDataPath build/PackageDerivedData \
    -clonedSourcePackagesDirPath build/SourcePackages \
    $PACKAGE_FLAGS \
    $ONLY
