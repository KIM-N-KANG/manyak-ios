import Foundation

/// 오픈소스 고지 목록의 항목입니다. 앱 빌드 단계가 의존성과 번들 글꼴의 라이선스를 모아 앱 번들에 JSON으로 둡니다.
public struct OpenSourceLicense: Decodable, Equatable, Sendable {
    public let name: String
    /// 라이선스 종류입니다. 목록을 이 값으로 묶습니다.
    public let license: String
    /// 라이선스 원문입니다. 찾지 못했으면 `nil`이고 화면은 주소만 엽니다.
    public let text: String?
    public let url: String?

    public init(name: String, license: String, text: String?, url: String?) {
        self.name = name
        self.license = license
        self.text = text
        self.url = url
    }

    /// 앱 번들의 목록입니다. 빌드 단계가 만들지 못했으면 비어 있습니다.
    public static func bundled(_ bundle: Bundle = .main) -> [OpenSourceLicense] {
        guard let url = bundle.url(forResource: "OpenSourceLicenses", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return [] }
        return (try? JSONDecoder().decode([OpenSourceLicense].self, from: data)) ?? []
    }
}
