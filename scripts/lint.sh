#!/bin/sh
# swift-format 검사와 SwiftLint를 실행합니다. 위반이 있으면 실패합니다.
# Xcode 빌드 단계와 커밋 전 로컬 검증이 같은 스크립트를 씁니다. CI는 린트를 돌리지 않습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Xcode 빌드 단계는 Homebrew 경로를 PATH에 넣지 않습니다.
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH

TARGETS="App/Manyak Core Feature Tests Package.swift"

echo "swift-format 검사"
# shellcheck disable=SC2086
xcrun swift-format lint --strict --recursive --parallel $TARGETS

if ! command -v swiftlint >/dev/null 2>&1; then
    echo "error: SwiftLint가 없습니다. brew install swiftlint로 설치합니다." >&2
    exit 1
fi

echo "SwiftLint 검사"
swiftlint lint --quiet
