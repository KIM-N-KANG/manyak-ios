import Foundation

/// 업데이트 판정이 비교하는 마케팅 버전입니다. 서버의 최소 버전 판정과 같은 형식만 받습니다.
///
/// 점으로 나눈 0 이상 정수 1~3개이고 자리마다 1~9자리 숫자입니다. 빠진 자리는 0(`1.2`는 `1.2.0`)이고 앞뒤 공백은
/// 무시합니다. 접미사, 네 자리 이상, 숫자가 아닌 문자가 있으면 버전이 아닙니다. 빌드 번호는 보지 않습니다.
public struct AppVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard (1...9).contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part)
            else { return nil }
            numbers.append(number)
        }
        while numbers.count < 3 { numbers.append(0) }
        (major, minor, patch) = (numbers[0], numbers[1], numbers[2])
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

/// 서버가 정한 iOS 앱 버전 정책입니다. 값이 없으면 그 단계가 없습니다.
public struct AppVersionPolicy: Equatable, Sendable {
    /// 이보다 낮으면 필수 업데이트입니다.
    public let minimumVersion: AppVersion?
    /// 이보다 낮으면 닫을 수 있는 업데이트 안내입니다.
    public let recommendedVersion: AppVersion?
    /// 업데이트 버튼이 여는 스토어 링크입니다. https이고 호스트가 있는 주소만 둡니다.
    public let storeURL: URL?

    public init(minimumVersion: AppVersion?, recommendedVersion: AppVersion?, storeURL: URL?) {
        self.minimumVersion = minimumVersion
        self.recommendedVersion = recommendedVersion
        self.storeURL = storeURL
    }
}

/// 지금 띄울 업데이트 안내입니다.
public enum AppUpdatePrompt: Equatable, Sendable {
    /// 닫을 수 없는 업데이트 화면입니다. 링크를 아직 받지 못했으면 버튼이 정책을 다시 읽습니다.
    case required(storeURL: URL?)
    /// 닫을 수 있는 안내입니다. 닫은 기록은 이 버전에 붙습니다.
    case recommended(version: AppVersion, storeURL: URL)
}

/// 필수 업데이트 화면의 버튼을 누른 결과입니다.
public enum RequiredUpdateAction: Equatable, Sendable {
    case openStore(URL)
    /// 정책을 다시 읽어도 링크를 받지 못했습니다. 스토어 앱에서 직접 업데이트하라고 안내합니다.
    case storeUnavailable
}

/// 권장 업데이트 안내를 닫은 기록입니다.
public struct AppUpdateDismissal: Equatable, Sendable {
    public let version: AppVersion
    public let dismissedAt: Date

    public init(version: AppVersion, dismissedAt: Date) {
        self.version = version
        self.dismissedAt = dismissedAt
    }
}
