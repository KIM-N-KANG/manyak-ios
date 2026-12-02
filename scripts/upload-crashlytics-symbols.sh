#!/bin/sh
# Crashlytics가 크래시를 기호화할 수 있게 Release 기기 빌드(Archive)의 dSYM을 올립니다.
# 앱 타깃의 빌드 단계가 실행합니다. Debug와 시뮬레이터 빌드는 수집하지 않으므로 올리지 않습니다.
set -eu

if [ "${CONFIGURATION}" != "Release" ] || [ "${PLATFORM_NAME}" != "iphoneos" ]; then
    exit 0
fi

# 설정 파일이 없으면 Release에서도 Crashlytics가 꺼지므로 그대로 내보내지 않게 여기서 멈춥니다.
plist="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/GoogleService-Info.plist"
if [ ! -f "$plist" ]; then
    echo "error: GoogleService-Info.plist가 앱 번들에 없습니다. Firebase 콘솔에서 받아 App/Manyak/에 두어야 Release 기기 빌드를 만들 수 있습니다." >&2
    exit 1
fi

# Xcode는 DerivedData 아래에, scripts/build.sh는 저장소의 build/ 아래에 패키지를 받습니다.
candidates="${BUILD_DIR%/Build/*}/SourcePackages ${SRCROOT}/../build/SourcePackages"
for packages in "${BUILD_DIR%/Build/*}/SourcePackages" "${SRCROOT}/../build/SourcePackages"; do
    run="${packages}/checkouts/firebase-ios-sdk/Crashlytics/run"
    if [ -x "$run" ]; then
        exec "$run"
    fi
done

echo "error: Crashlytics 업로드 스크립트(firebase-ios-sdk/Crashlytics/run)를 찾지 못했습니다. 살펴본 위치: ${candidates}" >&2
exit 1
