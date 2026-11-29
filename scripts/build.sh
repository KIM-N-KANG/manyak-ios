#!/bin/sh
# 시뮬레이터용 Debug 빌드를 만듭니다. 서명과 비밀값이 필요 없습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

xcodebuild build \
    -project App/Manyak.xcodeproj \
    -scheme Manyak \
    -configuration Debug \
    -destination "$DESTINATION" \
    -derivedDataPath build/DerivedData \
    -clonedSourcePackagesDirPath build/SourcePackages \
    CODE_SIGNING_ALLOWED=NO
