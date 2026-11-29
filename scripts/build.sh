#!/bin/sh
# 시뮬레이터용 Debug 빌드를 만듭니다. 서명과 비밀값이 필요 없습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

# CI가 Package.resolved와 같은 패키지 캐시를 되살렸을 때만 원격 저장소 갱신을 건너뜁니다.
PACKAGE_FLAGS=""
if [ "${MANYAK_SKIP_PACKAGE_UPDATES:-}" = 1 ]; then
    PACKAGE_FLAGS="-skipPackageUpdates"
fi

# shellcheck disable=SC2086
xcodebuild build \
    -project App/Manyak.xcodeproj \
    -scheme Manyak \
    -configuration Debug \
    -destination "$DESTINATION" \
    -derivedDataPath build/DerivedData \
    -clonedSourcePackagesDirPath build/SourcePackages \
    $PACKAGE_FLAGS \
    CODE_SIGNING_ALLOWED=NO
