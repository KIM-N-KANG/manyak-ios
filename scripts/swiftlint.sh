#!/bin/sh
# 고정한 SwiftLint를 실행합니다. 로컬 scripts/lint.sh와 Xcode Cloud가 같은 버전을 쓰게 합니다.
# 없으면 GitHub 릴리스의 portable_swiftlint.zip(arm64와 x86_64 공용 바이너리)을 받아 SHA-256을 확인한 뒤
# build/tools/ 아래에 둡니다. 버전을 올릴 때는 아래 두 값을 함께 바꾸고 scripts/verify.sh를 통과시킵니다.
#   scripts/swiftlint.sh lint --quiet
set -eu

VERSION=0.65.1
SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/build/tools/swiftlint-$VERSION"
BIN="$DIR/swiftlint"

if [ ! -x "$BIN" ]; then
    mkdir -p "$ROOT/build/tools"
    # 빌드 단계와 verify.sh가 동시에 받아도 반쯤 받은 파일을 실행하지 않게 임시 폴더에서 받아 옮깁니다.
    TMP="$(mktemp -d "$ROOT/build/tools/swiftlint.XXXXXX")"
    trap 'rm -rf "$TMP"' EXIT
    echo "SwiftLint ${VERSION}을 받습니다." >&2
    /usr/bin/curl -fsSL --retry 3 -o "$TMP/swiftlint.zip" \
        "https://github.com/realm/SwiftLint/releases/download/$VERSION/portable_swiftlint.zip"
    if ! echo "$SHA256  $TMP/swiftlint.zip" | /usr/bin/shasum -a 256 -c - >/dev/null; then
        echo "error: SwiftLint ${VERSION} 파일의 SHA-256이 고정값과 다릅니다." >&2
        exit 1
    fi
    /usr/bin/unzip -q "$TMP/swiftlint.zip" swiftlint -d "$TMP/out"
    if [ ! -x "$BIN" ]; then
        rm -rf "$DIR"
        mv "$TMP/out" "$DIR"
    fi
    rm -rf "$TMP"
    trap - EXIT
fi

exec "$BIN" "$@"
