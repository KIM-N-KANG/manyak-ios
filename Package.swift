// swift-tools-version: 6.2

import PackageDescription

// 타깃 사이 의존은 하네스 IOS 기반 문서의 허용 의존 표와 같아야 합니다.
// 표에 없는 의존을 추가하지 않습니다.

let base: [Target.Dependency] = [
    "ManyakCommon",
    "ManyakDesignSystem",
    "ManyakNavigation",
    "ManyakNetwork",
    "ManyakAnalytics",
    "ManyakAuth",
]

let package = Package(
    name: "ManyakKit",
    defaultLocalization: "ko",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ManyakCommon", targets: ["ManyakCommon"]),
        .library(name: "ManyakDesignSystem", targets: ["ManyakDesignSystem"]),
        .library(name: "ManyakNavigation", targets: ["ManyakNavigation"]),
        .library(name: "ManyakNetwork", targets: ["ManyakNetwork"]),
        .library(name: "ManyakAnalytics", targets: ["ManyakAnalytics"]),
        .library(name: "ManyakAuth", targets: ["ManyakAuth"]),
        .library(name: "ManyakReport", targets: ["ManyakReport"]),
        .library(name: "ManyakChat", targets: ["ManyakChat"]),
        .library(name: "ManyakCreate", targets: ["ManyakCreate"]),
        .library(name: "ManyakCredit", targets: ["ManyakCredit"]),
        .library(name: "ManyakHome", targets: ["ManyakHome"]),
        .library(name: "ManyakLegal", targets: ["ManyakLegal"]),
        .library(name: "ManyakLogin", targets: ["ManyakLogin"]),
        .library(name: "ManyakMy", targets: ["ManyakMy"]),
        .library(name: "ManyakNotice", targets: ["ManyakNotice"]),
        .library(name: "ManyakNotification", targets: ["ManyakNotification"]),
        .library(name: "ManyakOnboarding", targets: ["ManyakOnboarding"]),
        .library(name: "ManyakStory", targets: ["ManyakStory"]),
        .library(name: "ManyakStudio", targets: ["ManyakStudio"]),
    ],
    dependencies: [
        .package(url: "https://github.com/kean/Nuke.git", from: "14.0.0"),
        .package(url: "https://github.com/amplitude/Amplitude-Swift.git", from: "1.20.1"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", from: "13.2.0"),
        .package(url: "https://github.com/google/GoogleSignIn-iOS.git", from: "10.1.0"),
        .package(url: "https://github.com/kakao/kakao-ios-sdk.git", from: "2.30.0"),
    ],
    targets: [
        // 기반
        .target(
            name: "ManyakCommon",
            dependencies: [],
            path: "Core/ManyakCommon",
            resources: [.process("Resources")]
        ),
        .target(
            name: "ManyakDesignSystem",
            dependencies: [
                .product(name: "Nuke", package: "Nuke"),
                .product(name: "NukeUI", package: "Nuke"),
            ],
            path: "Core/ManyakDesignSystem",
            resources: [.process("Resources")]
        ),
        .target(name: "ManyakNavigation", dependencies: [], path: "Core/ManyakNavigation"),
        .target(name: "ManyakNetwork", dependencies: ["ManyakCommon"], path: "Core/ManyakNetwork"),
        .target(
            name: "ManyakAnalytics",
            dependencies: [
                "ManyakCommon",
                .product(name: "AmplitudeSwift", package: "Amplitude-Swift"),
                .product(name: "FirebaseCore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
            ],
            path: "Core/ManyakAnalytics"
        ),
        .target(
            name: "ManyakAuth",
            dependencies: [
                "ManyakCommon",
                "ManyakNetwork",
                .product(name: "GoogleSignIn", package: "GoogleSignIn-iOS"),
                .product(name: "KakaoSDKAuth", package: "kakao-ios-sdk"),
                .product(name: "KakaoSDKUser", package: "kakao-ios-sdk"),
                .product(name: "KakaoSDKCommon", package: "kakao-ios-sdk"),
            ],
            path: "Core/ManyakAuth"
        ),
        // 여러 기능이 함께 쓰는 신고
        .target(
            name: "ManyakReport",
            dependencies: ["ManyakCommon", "ManyakNetwork", "ManyakDesignSystem", "ManyakAnalytics"],
            path: "Core/ManyakReport",
            resources: [.process("Resources")]
        ),
        // 기능. 기능 타깃끼리는 의존하지 않습니다.
        .target(name: "ManyakChat", dependencies: base + ["ManyakReport"], path: "Feature/ManyakChat"),
        .target(name: "ManyakCreate", dependencies: base, path: "Feature/ManyakCreate"),
        .target(
            name: "ManyakCredit",
            dependencies: base,
            path: "Feature/ManyakCredit",
            resources: [.process("Resources")]
        ),
        .target(name: "ManyakHome", dependencies: base, path: "Feature/ManyakHome"),
        .target(
            name: "ManyakLegal",
            dependencies: base,
            path: "Feature/ManyakLegal",
            resources: [.process("Resources")]
        ),
        .target(
            name: "ManyakLogin",
            dependencies: base,
            path: "Feature/ManyakLogin",
            resources: [.process("Resources")]
        ),
        .target(
            name: "ManyakMy",
            dependencies: base,
            path: "Feature/ManyakMy",
            resources: [.process("Resources")]
        ),
        .target(name: "ManyakNotice", dependencies: base, path: "Feature/ManyakNotice"),
        .target(name: "ManyakNotification", dependencies: base, path: "Feature/ManyakNotification"),
        .target(name: "ManyakOnboarding", dependencies: base, path: "Feature/ManyakOnboarding"),
        .target(name: "ManyakStory", dependencies: base + ["ManyakReport"], path: "Feature/ManyakStory"),
        .target(name: "ManyakStudio", dependencies: base + ["ManyakReport"], path: "Feature/ManyakStudio"),
        // 테스트 타깃만 의존하는 공용 테스트 도구
        .target(name: "ManyakTesting", dependencies: ["ManyakCommon"], path: "Core/ManyakTesting"),
        // 단위 테스트
        .testTarget(
            name: "ManyakCommonTests",
            dependencies: ["ManyakCommon", "ManyakTesting"],
            path: "Tests/ManyakCommonTests"
        ),
        .testTarget(
            name: "ManyakTestingTests",
            dependencies: ["ManyakTesting", "ManyakCommon"],
            path: "Tests/ManyakTestingTests"
        ),
        .testTarget(
            name: "ManyakDesignSystemTests",
            dependencies: ["ManyakDesignSystem", "ManyakTesting"],
            path: "Tests/ManyakDesignSystemTests"
        ),
        .testTarget(
            name: "ManyakNavigationTests",
            dependencies: ["ManyakNavigation", "ManyakTesting"],
            path: "Tests/ManyakNavigationTests"
        ),
        .testTarget(
            name: "ManyakNetworkTests",
            dependencies: ["ManyakNetwork", "ManyakTesting"],
            path: "Tests/ManyakNetworkTests"
        ),
        .testTarget(
            name: "ManyakAnalyticsTests",
            dependencies: ["ManyakAnalytics", "ManyakTesting"],
            path: "Tests/ManyakAnalyticsTests"
        ),
        .testTarget(
            name: "ManyakAuthTests",
            dependencies: ["ManyakAuth", "ManyakTesting"],
            path: "Tests/ManyakAuthTests"
        ),
        .testTarget(
            name: "ManyakReportTests",
            dependencies: ["ManyakReport", "ManyakTesting"],
            path: "Tests/ManyakReportTests"
        ),
        .testTarget(
            name: "ManyakChatTests",
            dependencies: ["ManyakChat", "ManyakTesting"],
            path: "Tests/ManyakChatTests"
        ),
        .testTarget(
            name: "ManyakCreateTests",
            dependencies: ["ManyakCreate", "ManyakTesting"],
            path: "Tests/ManyakCreateTests"
        ),
        .testTarget(
            name: "ManyakCreditTests",
            dependencies: ["ManyakCredit", "ManyakTesting"],
            path: "Tests/ManyakCreditTests"
        ),
        .testTarget(
            name: "ManyakHomeTests",
            dependencies: ["ManyakHome", "ManyakTesting"],
            path: "Tests/ManyakHomeTests"
        ),
        .testTarget(
            name: "ManyakLegalTests",
            dependencies: ["ManyakLegal", "ManyakTesting"],
            path: "Tests/ManyakLegalTests"
        ),
        .testTarget(
            name: "ManyakLoginTests",
            dependencies: ["ManyakLogin", "ManyakTesting"],
            path: "Tests/ManyakLoginTests"
        ),
        .testTarget(name: "ManyakMyTests", dependencies: ["ManyakMy", "ManyakTesting"], path: "Tests/ManyakMyTests"),
        .testTarget(
            name: "ManyakNoticeTests",
            dependencies: ["ManyakNotice", "ManyakTesting"],
            path: "Tests/ManyakNoticeTests"
        ),
        .testTarget(
            name: "ManyakNotificationTests",
            dependencies: ["ManyakNotification", "ManyakTesting"],
            path: "Tests/ManyakNotificationTests"
        ),
        .testTarget(
            name: "ManyakOnboardingTests",
            dependencies: ["ManyakOnboarding", "ManyakTesting"],
            path: "Tests/ManyakOnboardingTests"
        ),
        .testTarget(
            name: "ManyakStoryTests",
            dependencies: ["ManyakStory", "ManyakTesting"],
            path: "Tests/ManyakStoryTests"
        ),
        .testTarget(
            name: "ManyakStudioTests",
            dependencies: ["ManyakStudio", "ManyakTesting"],
            path: "Tests/ManyakStudioTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
