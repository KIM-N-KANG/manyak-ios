#!/bin/sh
# swift-format 검사와 SwiftLint를 실행합니다. 위반이 있으면 실패합니다.
# Xcode 빌드 단계와 로컬 검증(scripts/verify.sh)이 같은 스크립트를 씁니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TARGETS="App/Manyak Core Feature Tests Package.swift"

echo "swift-format 검사"
# shellcheck disable=SC2086
xcrun swift-format lint --strict --recursive --parallel $TARGETS

# 로컬과 Xcode Cloud가 같은 버전을 쓰도록 scripts/swiftlint.sh의 고정 버전을 씁니다.
echo "SwiftLint 검사"
"$ROOT/scripts/swiftlint.sh" lint --quiet
