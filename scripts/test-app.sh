#!/bin/sh
# 앱을 호스트로 두는 테스트(App/ManyakAppTests)를 시뮬레이터에서 실행합니다.
# StoreKitTest가 로컬 StoreKit 구성 파일(Config/Manyak.storekit)의 상품과 거래를 앱 번들 안에서만 읽어 패키지 테스트와 나눕니다.
# 앱 빌드와 같은 DerivedData를 써서 scripts/build.sh 뒤에 돌리면 앱을 다시 빌드하지 않습니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DESTINATION="$("$ROOT/scripts/simulator.sh")"

xcodebuild test \
    -project App/Manyak.xcodeproj \
    -scheme Manyak \
    -configuration Debug \
    -destination "$DESTINATION" \
    -derivedDataPath build/DerivedData \
    -clonedSourcePackagesDirPath build/SourcePackages
