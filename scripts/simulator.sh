#!/bin/sh
# 빌드와 테스트에 쓸 시뮬레이터 destination을 출력합니다.
# MANYAK_SIMULATOR에 기기 이름을 주면 그 기기를, 없으면 사용할 수 있는 첫 iPhone을 씁니다.
set -eu

if [ -n "${MANYAK_SIMULATOR:-}" ]; then
    echo "platform=iOS Simulator,name=${MANYAK_SIMULATOR}"
    exit 0
fi

UDID="$(xcrun simctl list devices available | grep -E '^ +iPhone' | head -n 1 | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -n 1 || true)"
if [ -z "$UDID" ]; then
    echo "error: 사용할 수 있는 iPhone 시뮬레이터가 없습니다." >&2
    exit 1
fi
echo "platform=iOS Simulator,id=${UDID}"
