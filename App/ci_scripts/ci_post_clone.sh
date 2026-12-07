#!/bin/sh
# Xcode Cloud가 저장소를 받은 뒤 실행합니다. Xcode Cloud는 이 폴더가 Manyak.xcodeproj와 같은 위치에 있어야 찾습니다.
# 커밋하지 않는 Config/Local.xcconfig와 Config/Secrets.xcconfig를 워크플로 환경 변수로 만듭니다.
# Release 값이 하나라도 비면 빈 키로 TestFlight에 올라가지 않게 여기서 빌드를 멈춥니다.
# 값은 출력하지 않습니다.
set -eu

ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/../.." && pwd)}"
CONFIG="$ROOT/Config"

missing=""
for name in DEVELOPMENT_TEAM GOOGLE_IOS_CLIENT_ID_RELEASE GOOGLE_SERVER_CLIENT_ID_RELEASE \
    KAKAO_NATIVE_APP_KEY_RELEASE AMPLITUDE_API_KEY_RELEASE; do
    value="$(printenv "$name" || true)"
    if [ -z "$(printf '%s' "$value" | tr -d '[:space:]')" ]; then
        missing="$missing $name"
    fi
done
if [ -n "$missing" ]; then
    echo "error: Xcode Cloud 환경 변수가 비어 있습니다:$missing" >&2
    exit 1
fi

# xcconfig는 //부터 줄 끝을 주석으로 읽으므로 Secrets.example.xcconfig 규칙대로 /$()/로 바꿉니다.
xcconfig_value() {
    # shellcheck disable=SC2016 # $() 는 xcconfig에 그대로 적는 글자입니다.
    printenv "$1" | sed -e ':a' -e 's#//#/$()/#' -e 'ta'
}

umask 077

{
    echo "// ci_post_clone.sh가 Xcode Cloud 환경 변수로 만든 파일입니다."
    echo "DEVELOPMENT_TEAM = $(xcconfig_value DEVELOPMENT_TEAM)"
    # 업로드하는 빌드 번호는 Xcode Cloud 빌드 번호입니다. Archive의 빌드 번호도 같게 맞춥니다.
    if [ -n "${CI_BUILD_NUMBER:-}" ]; then
        echo "CURRENT_PROJECT_VERSION = $CI_BUILD_NUMBER"
    fi
} >"$CONFIG/Local.xcconfig"

{
    echo "// ci_post_clone.sh가 Xcode Cloud 환경 변수로 만든 파일입니다. Debug 키는 비웁니다."
    for key in GOOGLE_IOS_CLIENT_ID GOOGLE_SERVER_CLIENT_ID KAKAO_NATIVE_APP_KEY AMPLITUDE_API_KEY; do
        echo "${key}_DEBUG ="
        echo "${key}_RELEASE = $(xcconfig_value "${key}_RELEASE")"
    done
} >"$CONFIG/Secrets.xcconfig"

echo "Config/Local.xcconfig와 Config/Secrets.xcconfig를 만들었습니다."

# 앱 타깃의 "포맷과 린트 검사" 빌드 단계(scripts/lint.sh)가 SwiftLint를 씁니다. Xcode Cloud에는 없어 설치합니다.
if ! command -v swiftlint >/dev/null 2>&1; then
    brew install swiftlint
fi
