import Foundation

/// 외부 진입이 여는 곳입니다. 어느 경우에도 쌓여 있던 화면은 걷지 않습니다.
public enum EntryDestination: Hashable, Sendable {
    /// 그 탭을 선택하고 그 탭의 스택은 그대로 둡니다.
    case tab(MainTab)
    /// 현재 선택한 탭의 스택 위에 순서대로 쌓습니다. 탭은 바꾸지 않습니다.
    case stack([Route])

    public static let home = EntryDestination.tab(.home)
}

/// 앱 수준 보류 칸 하나에 두는 외부 진입입니다. 메모리에만 두고 소비 조건이 갖춰지면 목적지로 바꿉니다.
public enum ExternalEntry: Hashable, Sendable {
    case appLink(EntryDestination)
    /// 푸시는 특정 회원에게 보낸 알림이라 소비할 때 수신자를 현재 회원과 비교합니다.
    case push(EntryDestination, recipientId: String?)

    /// 전용 앱 열기 링크 `manyak://manyak.app{경로}`입니다. 다른 스킴과 호스트는 진입이 아니라 `nil`이며
    /// 화면을 바꾸지 않습니다. 경로만 쓰고 쿼리, 조각, 포트와 사용자 정보는 버립니다.
    public init?(appLink url: URL) {
        guard url.scheme?.lowercased() == "manyak", url.host()?.lowercased() == "manyak.app",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        let target = EntryTarget(percentEncodedPath: components.percentEncodedPath, query: [])
        self = .appLink(target.flatMap { $0.opensFromAppLink ? $0.destination : nil } ?? .home)
    }

    /// 알림을 눌렀을 때 읽은 `deepLink`와 `recipientId`입니다. 해석하지 못한 링크는 홈입니다.
    /// 알림 종류와 식별자로 목적지를 대신 정하지 않습니다.
    public init(pushDeepLink deepLink: String?, recipientId: String?) {
        let destination = deepLink.flatMap(EntryLink.destination(forWebLink:)) ?? .home
        self = .push(destination, recipientId: recipientId)
    }

    /// 수신자가 없거나 현재 회원과 다른 푸시는 홈으로 바꿉니다. 게스트(`nil`)는 누구에게 온 푸시든 홈입니다.
    public func destination(currentMemberId: String?) -> EntryDestination {
        switch self {
        case .appLink(let destination):
            destination
        case .push(let destination, let recipientId):
            recipientId != nil && recipientId == currentMemberId ? destination : .home
        }
    }
}

/// 푸시와 알림함이 실어 오는 웹 주소의 해석입니다.
public enum EntryLink {
    /// 스킴 `https`, 호스트 `manyak.app` 또는 `www.manyak.app`, 기본 포트이고 사용자 정보가 없는 주소의
    /// 아는 경로만 목적지가 됩니다. 그 밖은 `nil`이며 푸시는 홈으로, 알림함은 자기 대체 순서로 처리합니다.
    public static func destination(forWebLink link: String) -> EntryDestination? {
        guard let components = URLComponents(string: link),
            components.scheme?.lowercased() == "https",
            let host = components.host?.lowercased(), allowedHosts.contains(host),
            components.port == nil || components.port == 443,
            components.user == nil, components.password == nil
        else { return nil }
        return EntryTarget(
            percentEncodedPath: components.percentEncodedPath,
            query: components.queryItems ?? []
        )?.destination
    }

    private static let allowedHosts: Set<String> = ["manyak.app", "www.manyak.app"]
}

/// 진입 목적지 표의 경로 하나입니다. 진입 종류마다 허용하는 목적지가 다릅니다.
private enum EntryTarget {
    case storyDetail(storyId: String)
    case noticeList
    case noticeDetail(noticeId: String)
    case studio
    case creditCharge(CreditChargeTab)

    init?(percentEncodedPath: String, query: [URLQueryItem]) {
        // 맨 앞 빗금과 끝 빗금 하나만 허용하고 빈 조각이 생기는 겹친 빗금은 모르는 경로로 봅니다.
        var encoded = percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        if encoded.first?.isEmpty == true { encoded.removeFirst() }
        if encoded.last?.isEmpty == true { encoded.removeLast() }
        var segments: [String] = []
        for piece in encoded {
            guard let segment = piece.removingPercentEncoding, Self.isPlainSegment(segment) else { return nil }
            segments.append(segment)
        }
        switch segments {
        case let path where path.count == 2 && path[0] == "stories":
            self = .storyDetail(storyId: path[1])
        case ["notices"]:
            self = .noticeList
        case let path where path.count == 2 && path[0] == "notices":
            self = .noticeDetail(noticeId: path[1])
        case ["studio"]:
            self = .studio
        case ["my", "credits"]:
            // 같은 키가 여러 번 오면 첫 값만 봅니다. 정확히 `free`, `history`일 때만 그 탭이고 나머지는 구매 탭입니다.
            let tab: CreditChargeTab =
                switch query.first(where: { $0.name == "tab" })?.value {
                case "free": .freeCharge
                case "history": .history
                default: .purchase
                }
            self = .creditCharge(tab)
        default:
            return nil
        }
    }

    /// 식별자는 화면이 요청 경로에 그대로 넣으므로 디코딩한 빗금, 점 경로, 공백과 제어 문자를 받지 않습니다.
    /// 받으면 외부 링크 하나로 인증 요청이 다른 API 경로로 갈 수 있습니다.
    private static func isPlainSegment(_ segment: String) -> Bool {
        guard !segment.isEmpty, segment != ".", segment != ".." else { return false }
        let disallowed = CharacterSet(charactersIn: "/\\").union(.whitespacesAndNewlines).union(.controlCharacters)
        return segment.unicodeScalars.allSatisfy { !disallowed.contains($0) }
    }

    var destination: EntryDestination {
        switch self {
        case .storyDetail(let storyId): .stack([.storyDetail(storyId: storyId)])
        case .noticeList: .stack([.noticeList])
        // 뒤로 가면 공지 목록에 닿도록 목록 위에 상세를 쌓습니다.
        case .noticeDetail(let noticeId): .stack([.noticeList, .noticeDetail(noticeId: noticeId)])
        case .studio: .tab(.studio)
        case .creditCharge(let tab): .stack([.creditCharge(initialTab: tab)])
        }
    }

    /// 앱 열기 링크는 제작 탭과 이프 충전을 열지 않고 홈으로 보냅니다.
    var opensFromAppLink: Bool {
        switch self {
        case .storyDetail, .noticeList, .noticeDetail: true
        case .studio, .creditCharge: false
        }
    }
}
