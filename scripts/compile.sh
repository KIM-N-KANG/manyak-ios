#!/bin/sh
# 로컬 패키지의 모든 타깃과 테스트 코드를 컴파일만 합니다. 테스트를 실행하지 않고 시뮬레이터를 띄우지 않습니다.
# CI가 깨끗한 체크아웃에서 돌립니다. 테스트 실행은 scripts/test.sh, PR 전 전체 검증은 scripts/verify.sh입니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

xcodebuild build-for-testing \
    -scheme ManyakKit-Package \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath build/PackageDerivedData \
    -clonedSourcePackagesDirPath build/SourcePackages
