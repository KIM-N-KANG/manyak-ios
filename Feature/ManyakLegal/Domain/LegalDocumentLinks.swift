import Foundation
import ManyakNavigation

/// 법적 문서의 웹 주소와 문서 화면 안 이동 규칙입니다.
///
/// 앱은 본문을 복제하지 않고 웹 페이지를 엽니다. 본문 정본이 웹 한 곳이라 플랫폼 사이 시행일과 버전이 갈라지지 않는 대신
/// 오프라인에서는 열리지 않습니다.
public struct LegalDocumentLinks: Sendable, Equatable {
    private let webBase: URL

    /// `webBase`는 웹 사이트의 기준 주소(`https://manyak.app`)입니다.
    public init(webBase: URL) {
        self.webBase = webBase
    }

    /// 빌드 설정 `MANYAK_WEB_URL`이 `Info.plist`의 `ManyakWebURL`로 들어옵니다. 주소로 읽을 수 없으면 `nil`입니다.
    public init?(infoDictionary: [String: Any]) {
        guard let text = infoDictionary["ManyakWebURL"] as? String,
            let url = URL(string: text.trimmingCharacters(in: .whitespaces)), url.host() != nil
        else { return nil }
        self.init(webBase: url)
    }

    func url(for document: LegalDocument) -> URL {
        webBase.appending(path: document.path)
    }

    /// 문서 화면 안에서 `url`로 가려는 이동의 처리입니다.
    ///
    /// 웹의 클라이언트 라우팅 링크는 이 검사에 걸리지 않으므로 웹이 문서 안에서 지웁니다.
    func navigation(to url: URL) -> LegalNavigation {
        guard let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
            let host = url.host(), url.user() == nil, url.password() == nil
        else { return .blocked }
        guard host.caseInsensitiveCompare(webBase.host() ?? "") == .orderedSame else { return .external }
        // 같은 사이트의 문서 밖 화면은 앱 안 웹 보기에서 회원 기능처럼 보이므로 열지 않습니다.
        let isDocument =
            scheme == webBase.scheme?.lowercased() && url.port == webBase.port
            && LegalDocument.allPaths.contains(Self.trimmedPath(url))
        return isDocument ? .document : .blocked
    }

    private static func trimmedPath(_ url: URL) -> String {
        var path = url.path()
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }
}

enum LegalNavigation: Equatable {
    /// 문서 화면 안에서 엽니다.
    case document
    /// 앱 밖 브라우저로 엽니다.
    case external
    /// 열지 않습니다.
    case blocked
}

extension LegalDocument {
    fileprivate var path: String {
        switch self {
        case .terms: "terms"
        case .privacy: "privacy"
        }
    }

    fileprivate static let allPaths = Set([LegalDocument.terms, .privacy].map { "/\($0.path)" })
}
