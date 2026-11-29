#!/bin/sh
# CI 러너에 설치된 Xcode 27 가운데 가장 높은 버전을 고르고 빌드 번호를 GITHUB_OUTPUT의 build로 내보냅니다.
# 프로젝트는 Xcode 27 이상과 iOS 26 SDK가 필요해 Xcode 27이 없으면 바로 실패합니다.
set -eu

XCODE="$(ls -d /Applications/Xcode_27*.app 2>/dev/null | sort -V | tail -n 1)"
if [ -z "$XCODE" ]; then
    echo "::error::러너에 Xcode 27이 없습니다. 설치된 Xcode:"
    ls -d /Applications/Xcode*.app
    exit 1
fi
sudo xcode-select -s "$XCODE"
xcodebuild -version

# 캐시 키에 Xcode 빌드 번호를 넣어 Xcode가 바뀌면 다른 컴파일러의 산출물을 쓰지 않게 합니다.
BUILD="$(xcodebuild -version | awk '/Build version/ {print $3}')"
if [ -z "$BUILD" ]; then
    echo "::error::Xcode 빌드 번호를 읽지 못했습니다."
    exit 1
fi
echo "build=$BUILD" >> "$GITHUB_OUTPUT"
