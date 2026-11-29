import Foundation
import Testing

/// iOS 앱에는 이프 구매가 없습니다. 앱이 보이는 문구와 소스 전체를 읽어 구매로 이끄는 문구와 경로가 들어오지 않게 막습니다.
///
/// 저장소의 문구 카탈로그와 Swift 소스를 직접 읽습니다. 시뮬레이터 테스트는 Mac의 파일을 읽을 수 있습니다.
@Suite("구매 경로 없음")
struct NoPurchasePathTests {
    /// 이미 일어난 변동의 기록이라 그대로 두는 내역 사유 라벨입니다.
    private static let allowedKeys: Set<String> = ["credit_reason_purchase", "credit_reason_purchase_reversal"]
    private static let forbiddenWords = ["구매", "결제", "웹", "상품", "가격", "스토어", "할인", "http"]
    /// Android에만 있는 웹 구매 안내입니다. iOS로 옮기지 않습니다.
    private static let forbiddenKeys = ["credit_purchase_notice", "credit_purchase_notice_tooltip"]
    private static let sourceRoots = ["App/Manyak", "Core", "Feature"]

    private static let repositoryRoot = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func files(withExtension pathExtension: String) -> [URL] {
        sourceRoots.flatMap { root -> [URL] in
            let directory = repositoryRoot.appending(path: root)
            let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
            return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == pathExtension }
        }
    }

    /// 카탈로그의 키와 한국어 값입니다.
    private static func catalogEntries(_ url: URL) throws -> [(key: String, value: String)] {
        let data = try Data(contentsOf: url)
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        return strings.compactMap { key, entry in
            let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
            let unit = (localizations?["ko"] as? [String: Any])?["stringUnit"] as? [String: Any]
            return (unit?["value"] as? String).map { (key, $0) }
        }
    }

    @Test("검사가 저장소의 문구 카탈로그를 실제로 읽는다")
    func readsCatalogs() throws {
        let catalogs = Self.files(withExtension: "xcstrings")
        #expect(catalogs.count >= 3)
        let keys = try catalogs.flatMap { try Self.catalogEntries($0) }.map(\.key)
        #expect(keys.contains("credit_shortage_charge"))
        #expect(keys.contains("credit_reason_purchase"))
    }

    @Test("어느 문구 카탈로그에도 구매, 결제와 웹 충전으로 이끄는 문구가 없다")
    func noPurchaseCopy() throws {
        var violations: [String] = []
        for catalog in Self.files(withExtension: "xcstrings") {
            for entry in try Self.catalogEntries(catalog) {
                if Self.forbiddenKeys.contains(entry.key) {
                    violations.append("\(catalog.lastPathComponent): \(entry.key)")
                    continue
                }
                guard !Self.allowedKeys.contains(entry.key) else { continue }
                let lowered = entry.value.lowercased()
                for word in Self.forbiddenWords where lowered.contains(word) {
                    violations.append("\(catalog.deletingLastPathComponent().path()): \(entry.key) = \(entry.value)")
                }
            }
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("어느 소스도 StoreKit을 쓰거나 상품 목록과 웹 충전 주문 API를 부르지 않는다")
    func noPurchaseCode() throws {
        let patterns = ["import StoreKit", "credits/products", "credits/orders", "SKPayment", "Product.products"]
        var violations: [String] = []
        let sources = Self.files(withExtension: "swift")
        #expect(sources.count > 50)
        for source in sources {
            let text = try String(contentsOf: source, encoding: .utf8)
            for pattern in patterns where text.contains(pattern) {
                violations.append("\(source.lastPathComponent): \(pattern)")
            }
        }
        for manifest in ["Package.swift", "App/Manyak.xcodeproj/project.pbxproj"] {
            let text = try String(contentsOf: Self.repositoryRoot.appending(path: manifest), encoding: .utf8)
            if text.contains("StoreKit") {
                violations.append("\(manifest): StoreKit")
            }
        }
        #expect(violations.isEmpty, "\(violations)")
    }
}
