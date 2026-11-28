#!/bin/sh
# 시뮬레이터에서 로컬 패키지의 단위 테스트를 실행합니다.
#   scripts/test.sh                      전체 테스트
#   scripts/test.sh ManyakCommonTests    한 테스트 타깃만
# 저장소 루트에는 Xcode 프로젝트가 없어 xcodebuild가 Package.swift의 스킴을 씁니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

ONLY=""
for TARGET in "$@"; do
    ONLY="$ONLY -only-testing:$TARGET"
done

# shellcheck disable=SC2086
xcodebuild test \
    -scheme ManyakKit-Package \
    -destination "$DESTINATION" \
    -derivedDataPath build/PackageDerivedData \
    $ONLY
