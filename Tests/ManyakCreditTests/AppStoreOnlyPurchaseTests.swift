import Foundation
import Testing

/// iOS 앱의 이프 구매는 App Store 결제 하나입니다. 앱이 보이는 문구와 소스 전체를 읽어 다른 결제로 이끄는 문구와 경로가
/// 들어오지 않게 막고, StoreKit과 로컬 StoreKit 구성 파일이 정한 자리에만 있는지 봅니다.
///
/// 저장소의 문구 카탈로그, Swift 소스와 빌드 설정을 직접 읽습니다. 시뮬레이터 테스트는 Mac의 파일을 읽을 수 있습니다.
@Suite("구매는 App Store 결제만")
struct AppStoreOnlyPurchaseTests {
    /// 웹 결제창으로 이끄는 말입니다. 내역 사유 라벨처럼 이미 일어난 변동의 기록은 이 말을 쓰지 않습니다.
    private static let forbiddenWords = ["웹", "그로블", "groble", "http"]
    /// Android에만 있던 웹 구매 안내입니다. iOS로 옮기지 않습니다.
    private static let forbiddenKeys = ["credit_purchase_notice", "credit_purchase_notice_tooltip"]
    /// 소스와 설정 어디에도 나오면 안 되는 다른 결제 경로입니다. 대소문자를 가리지 않습니다.
    private static let forbiddenCode = [
        "external-purchase", "externalpurchase", "credits/orders", "skpayment", "groble",
    ]
    /// StoreKit을 가져오는 유일한 파일입니다. StoreKit 타입은 이 파일 밖으로 나가지 않습니다.
    private static let storeKitOwner = "Feature/ManyakCredit/Data/StoreKitBilling.swift"
    /// 로컬 StoreKit 구성 파일로 결제 구현을 돌리는 앱 호스트 테스트 폴더입니다. StoreKitTest는 여기서만 가져옵니다.
    private static let storeKitTestFolder = "App/ManyakAppTests/"
    /// 로컬 결제 확인용 구성 파일입니다. 앱 타깃 리소스가 아니라 스킴과 테스트만 읽습니다.
    private static let storeKitConfiguration = "Config/Manyak.storekit"
    private static let sourceRoots = ["App", "Config", "Core", "Feature"]

    private static let repositoryRoot = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static var allFiles: [URL] {
        sourceRoots.flatMap { root -> [URL] in
            let directory = repositoryRoot.appending(path: root)
            let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
            return enumerator?.allObjects as? [URL] ?? []
        }
    }

    private static func files(withExtensions extensions: Set<String>) -> [URL] {
        allFiles.filter { extensions.contains($0.pathExtension) }
    }

    /// 문구 검사에서 빼는 폴더의 파일입니다. 테스트 소스는 금지어를 검사 값으로 담고 있어 가져오기 검사에만 씁니다.
    private static func files(in root: String, withExtension pathExtension: String) -> [URL] {
        let enumerator = FileManager.default.enumerator(
            at: repositoryRoot.appending(path: root),
            includingPropertiesForKeys: nil
        )
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == pathExtension }
    }

    private static func relativePath(_ url: URL) -> String {
        String(url.standardizedFileURL.path().dropFirst(repositoryRoot.standardizedFileURL.path().count))
    }

    /// 카탈로그의 키와 한국어 값입니다. 한국어 단일 값이 없는 항목은 검사하지 못하므로 실패로 돌려줍니다.
    private static func catalogEntries(_ url: URL) throws -> [(key: String, value: String)] {
        let data = try Data(contentsOf: url)
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        return try strings.map { key, entry in
            let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
            let unit = (localizations?["ko"] as? [String: Any])?["stringUnit"] as? [String: Any]
            let value = try #require(unit?["value"] as? String, "\(url.lastPathComponent): \(key)")
            return (key, value)
        }
    }

    /// Swift 소스의 문자열 리터럴입니다. 화면 코드에 직접 쓴 문구와 접근성 이름을 함께 봅니다.
    private static func stringLiterals(in text: String) -> [String] {
        text.matches(of: /"([^"\n]*)"/).map { String($0.output.1) }
    }

    @Test("검사가 저장소의 문구 카탈로그와 소스를 실제로 읽는다")
    func readsSources() throws {
        let catalogs = Self.files(withExtensions: ["xcstrings"])
        #expect(catalogs.count >= 3)
        let keys = try catalogs.flatMap { try Self.catalogEntries($0) }.map(\.key)
        #expect(keys.contains("credit_charge_tab_purchase"))
        #expect(keys.contains("credit_purchase_terms_contact"))
        #expect(Self.files(withExtensions: ["swift"]).count > 50)
        #expect(Self.files(withExtensions: ["plist", "xcconfig", "pbxproj"]).count >= 5)
        #expect(Self.files(withExtensions: ["swift"]).contains { Self.relativePath($0) == Self.storeKitOwner })
    }

    @Test("어느 문구 카탈로그와 소스 문자열에도 웹 결제로 이끄는 문구가 없다")
    func noWebPurchaseCopy() throws {
        var violations: [String] = []
        func check(_ text: String, from source: String, words: [String]) {
            let lowered = text.lowercased()
            if words.contains(where: lowered.contains) {
                violations.append("\(source): \(text)")
            }
        }
        for catalog in Self.files(withExtensions: ["xcstrings"]) {
            for entry in try Self.catalogEntries(catalog) {
                if Self.forbiddenKeys.contains(entry.key) {
                    violations.append("\(catalog.lastPathComponent): \(entry.key)")
                }
                check(entry.value, from: "\(catalog.lastPathComponent) \(entry.key)", words: Self.forbiddenWords)
            }
        }
        // 소스의 URL 리터럴은 요청 계층의 주소라 http는 빼고 봅니다.
        let sourceWords = Self.forbiddenWords.filter { $0 != "http" }
        for source in Self.files(withExtensions: ["swift"]) {
            for literal in Self.stringLiterals(in: try String(contentsOf: source, encoding: .utf8)) {
                check(literal, from: source.lastPathComponent, words: sourceWords)
            }
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("어느 소스와 빌드 설정도 외부 구매 자격, 웹 충전 주문 API와 웹 결제창을 쓰지 않는다")
    func noOtherPaymentPath() throws {
        var violations: [String] = []
        for file in Self.files(withExtensions: ["swift", "plist", "entitlements", "xcconfig", "pbxproj"]) {
            let text = try String(contentsOf: file, encoding: .utf8).lowercased()
            for pattern in Self.forbiddenCode where text.contains(pattern) {
                violations.append("\(file.lastPathComponent): \(pattern)")
            }
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("StoreKit은 ManyakCredit의 결제 구현 한 파일만 가져오고, StoreKit 구성 파일은 앱 번들에 들어가지 않는다")
    func storeKitStaysInOwner() throws {
        // 패키지 테스트 소스까지 봅니다. 속성, 접근 수준과 선언 단위 가져오기(`import struct StoreKit.Product`)도 잡습니다.
        let swiftFiles = Self.files(withExtensions: ["swift"]) + Self.files(in: "Tests", withExtension: "swift")
        func importers(of module: String) throws -> [String] {
            let pattern = try Regex(
                #"^\s*(@\w+\s+)*((public|package|internal|fileprivate|private)\s+)?import\s+"#
                    + #"((typealias|struct|class|enum|protocol|let|var|func)\s+)?"# + module + #"(\.|\s|$)"#
            ).anchorsMatchLineEndings()
            return try swiftFiles.filter { file in
                try String(contentsOf: file, encoding: .utf8).contains(pattern)
            }.map(Self.relativePath)
        }
        #expect(try importers(of: "StoreKit") == [Self.storeKitOwner])
        let testImporters = try importers(of: "StoreKitTest")
        #expect(!testImporters.isEmpty)
        #expect(testImporters.allSatisfy { $0.hasPrefix(Self.storeKitTestFolder) })
        // StoreKit은 결제 구현의 가져오기로만 연결합니다. 매니페스트에서 다른 타깃에 연결하지 않습니다.
        let manifest = try String(contentsOf: Self.repositoryRoot.appending(path: "Package.swift"), encoding: .utf8)
        #expect(!manifest.lowercased().contains("storekit"))

        let configurations = Self.files(withExtensions: ["storekit"]).map(Self.relativePath)
        #expect(configurations == [Self.storeKitConfiguration])
        // 앱 타깃 폴더는 Xcode 폴더 동기화라 그 안의 파일은 모두 번들 리소스가 됩니다. 구성 파일은 그 밖에 두고
        // 프로젝트 파일에도 참조하지 않아 출시 빌드에 들어가지 않습니다. 스킴의 실행 설정과 테스트만 경로로 읽습니다.
        for project in Self.files(withExtensions: ["pbxproj"]) {
            #expect(!(try String(contentsOf: project, encoding: .utf8)).contains(".storekit"))
        }
    }
}
