#!/bin/sh
# 시뮬레이터용 Debug 빌드를 만듭니다. 서명 팀과 비밀값이 필요 없습니다.
# 시뮬레이터 빌드는 Config/Debug.xcconfig가 ad-hoc으로 서명해 Keychain을 쓸 수 있습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

# MANYAK_SKIP_PACKAGE_UPDATES=1이면 원격 저장소 갱신을 건너뜁니다. CI는 앱 빌드를 돌리지 않습니다.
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
    $PACKAGE_FLAGS
