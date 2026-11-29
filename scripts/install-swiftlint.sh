#!/bin/sh
# CI에서 고정 버전의 SwiftLint 릴리스 바이너리를 체크섬 확인 뒤 받아 PATH에 더합니다.
# brew install은 러너 상태에 따라 수 분씩 걸립니다. 버전을 올릴 때는 로컬 swiftlint와 같은 버전으로 맞추고 체크섬도 바꿉니다.
set -eu

VERSION=0.65.1
SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
DIR="$RUNNER_TEMP/swiftlint"

mkdir -p "$DIR"
curl -fsSL --retry 3 -o "$DIR/swiftlint.zip" \
    "https://github.com/realm/SwiftLint/releases/download/$VERSION/portable_swiftlint.zip"
echo "$SHA256  $DIR/swiftlint.zip" | shasum -a 256 -c -
unzip -q -o "$DIR/swiftlint.zip" swiftlint -d "$DIR"
echo "$DIR" >> "$GITHUB_PATH"
"$DIR/swiftlint" version
