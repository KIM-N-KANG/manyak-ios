import Foundation

extension OpenSourceLicense {
    /// 앱 번들의 목록입니다. 빌드 단계가 만들지 못했으면 비어 있습니다.
    public static func bundled(_ bundle: Bundle = .main) -> [OpenSourceLicense] {
        guard let url = bundle.url(forResource: "OpenSourceLicenses", withExtension: "json"),
            let data = try? Data(contentsOf: url)
        else { return [] }
        return (try? JSONDecoder().decode([OpenSourceLicense].self, from: data)) ?? []
    }
}
