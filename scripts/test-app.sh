#!/bin/sh
# 앱을 호스트로 두는 테스트(App/ManyakAppTests)를 시뮬레이터에서 실행합니다.
# StoreKitTest가 로컬 StoreKit 구성 파일(Config/Manyak.storekit)의 상품과 거래를 앱 번들 안에서만 읽어 패키지 테스트와 나눕니다.
# 앱 빌드와 같은 DerivedData를 써서 scripts/build.sh 뒤에 돌리면 앱을 다시 빌드하지 않습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"
SETUP="ManyakAppTests/StoreKitTestSetup"

xcodebuild_app() {
    xcodebuild "$@" \
        -project App/Manyak.xcodeproj \
        -scheme Manyak \
        -configuration Debug \
        -destination "$DESTINATION" \
        -derivedDataPath build/DerivedData \
        -clonedSourcePackagesDirPath build/SourcePackages
}

xcodebuild_app build-for-testing
# 새로 설치한 앱은 첫 프로세스의 StoreKit 연결이 Sandbox에 남으므로 테스트 구성만 등록하는 실행을 먼저 따로 돌립니다.
# 이유는 StoreKitTestSetup.swift에 있습니다.
xcodebuild_app test-without-building -only-testing:"$SETUP"
xcodebuild_app test-without-building -skip-testing:"$SETUP"
