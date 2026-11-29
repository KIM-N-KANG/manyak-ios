import Foundation
import Testing

/// iOS 앱에는 이프 구매가 없습니다. 앱이 보이는 문구와 소스 전체를 읽어 구매로 이끄는 문구와 경로가 들어오지 않게 막습니다.
///
/// 저장소의 문구 카탈로그, Swift 소스와 빌드 설정을 직접 읽습니다. 시뮬레이터 테스트는 Mac의 파일을 읽을 수 있습니다.
@Suite("구매 경로 없음")
struct NoPurchasePathTests {
    /// 이미 일어난 변동의 기록이라 그대로 두는 내역 사유 라벨입니다.
    private static let allowedKeys: Set<String> = ["credit_reason_purchase", "credit_reason_purchase_reversal"]
    private static let forbiddenWords = ["구매", "결제", "웹", "상품", "가격", "스토어", "할인", "http"]
    /// Android에만 있는 웹 구매 안내입니다. iOS로 옮기지 않습니다.
    private static let forbiddenKeys = ["credit_purchase_notice", "credit_purchase_notice_tooltip"]
    /// 소스와 설정 어디에도 나오면 안 되는 구매 경로입니다. 대소문자를 가리지 않습니다.
    private static let forbiddenCode = [
        "storekit", "external-purchase", "credits/products", "credits/orders", "skpayment",
    ]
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
        #expect(keys.contains("credit_shortage_charge"))
        #expect(keys.contains("credit_reason_purchase"))
        #expect(Self.files(withExtensions: ["swift"]).count > 50)
        #expect(Self.files(withExtensions: ["plist", "xcconfig", "pbxproj"]).count >= 5)
    }

    @Test("어느 문구 카탈로그와 소스 문자열에도 구매, 결제와 웹 충전으로 이끄는 문구가 없다")
    func noPurchaseCopy() throws {
        var violations: [String] = []
        func check(_ text: String, from source: String, words: [String]) {
            let lowered = text.lowercased()
            if words.contains(where: lowered.contains) {
                violations.append("\(source): \(text)")
            }
        }
        for catalog in Self.files(withExtensions: ["xcstrings"]) {
            for entry in try Self.catalogEntries(catalog) where !Self.allowedKeys.contains(entry.key) {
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

    @Test("어느 소스와 빌드 설정도 StoreKit, 외부 구매 자격, 상품 목록과 웹 충전 주문 API를 쓰지 않는다")
    func noPurchaseCode() throws {
        var violations: [String] = []
        for file in Self.files(withExtensions: ["swift", "plist", "entitlements", "xcconfig", "pbxproj", "storekit"]) {
            if file.pathExtension == "storekit" {
                violations.append(file.lastPathComponent)
                continue
            }
            let text = try String(contentsOf: file, encoding: .utf8).lowercased()
            for pattern in Self.forbiddenCode where text.contains(pattern) {
                violations.append("\(file.lastPathComponent): \(pattern)")
            }
        }
        let manifest = try String(contentsOf: Self.repositoryRoot.appending(path: "Package.swift"), encoding: .utf8)
        if manifest.lowercased().contains("storekit") {
            violations.append("Package.swift: storekit")
        }
        #expect(violations.isEmpty, "\(violations)")
    }
}
