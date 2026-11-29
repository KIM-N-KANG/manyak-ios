import Foundation
import Testing

@testable import ManyakMy

@Suite("오픈소스 고지 목록")
struct OpenSourceLicenseTests {
    private func item(_ name: String, _ license: String) -> OpenSourceLicense {
        OpenSourceLicense(name: name, license: license, text: "본문", url: nil)
    }

    @Test("항목이 많은 라이선스부터 묶고 묶음 안은 이름순이며 같은 이름은 한 번만 둔다")
    func groups() {
        let groups = OpenSourceLicenseGroups.make([
            item("Nuke", "MIT License"),
            item("firebase-ios-sdk", "Apache License 2.0"),
            item("Alamofire", "MIT License"),
            item("abseil", "Apache License 2.0"),
            item("GoogleUtilities", "Apache License 2.0"),
            item("nuke", "MIT License"),
            item("leveldb", "BSD 3-Clause License"),
        ])

        #expect(groups.map(\.license) == ["Apache License 2.0", "MIT License", "BSD 3-Clause License"])
        #expect(groups[0].items.map(\.name) == ["abseil", "firebase-ios-sdk", "GoogleUtilities"])
        #expect(groups[1].items.map(\.name) == ["Alamofire", "Nuke"])
    }

    @Test("빌드 단계가 만든 JSON을 읽고 원문이 없는 항목도 받는다")
    func decodesGeneratedJSON() throws {
        let json =
            #"[{"license":"MIT License","name":"Nuke","text":"MIT","url":"https://github.com/kean/Nuke"},"#
            + #"{"license":"기타 라이선스","name":"x","text":null,"url":"https://example.com/x"}]"#
        let decoded = try JSONDecoder().decode([OpenSourceLicense].self, from: Data(json.utf8))
        #expect(decoded.count == 2)
        #expect(decoded[1].text == nil)
    }

    @Test("같은 이름이 겹치면 원문이 있는 항목을 남긴다")
    func prefersEntryWithText() {
        let groups = OpenSourceLicenseGroups.make([
            OpenSourceLicense(name: "Nuke", license: "MIT License", text: nil, url: "https://github.com/kean/Nuke"),
            OpenSourceLicense(name: "nuke", license: "MIT License", text: "MIT", url: nil),
        ])
        #expect(groups.first?.items.map(\.text) == ["MIT"])
    }
}
