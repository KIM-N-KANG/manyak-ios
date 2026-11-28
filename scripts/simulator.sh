#!/bin/sh
# 빌드와 테스트에 쓸 시뮬레이터 destination을 출력합니다.
# MANYAK_SIMULATOR에 기기 이름을 주면 그 기기를 씁니다.
# 없으면 iOS 26 이상 런타임 가운데 가장 높은 버전의 첫 iPhone을 씁니다.
set -eu

if [ -n "${MANYAK_SIMULATOR:-}" ]; then
    echo "platform=iOS Simulator,name=${MANYAK_SIMULATOR}"
    exit 0
fi

UDID="$(xcrun simctl list devices available | awk '
    /^-- iOS [0-9]/ {
        split($3, version, ".")
        major = version[1] + 0
        minor = version[2] + 0
        current = (major >= 26) ? major * 1000 + minor : 0
        next
    }
    /^-- / { current = 0; next }
    current > 0 && /^ +iPhone/ && current > best {
        if (match($0, /[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}/)) {
            best = current
            udid = substr($0, RSTART, RLENGTH)
        }
    }
    END { print udid }
')"

if [ -z "$UDID" ]; then
    echo "error: iOS 26 이상의 iPhone 시뮬레이터가 없습니다." >&2
    exit 1
fi
echo "platform=iOS Simulator,id=${UDID}"
