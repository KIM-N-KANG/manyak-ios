import Foundation
import ManyakDesignSystem
import SwiftUI
import Testing

/// 실행 화면 바탕은 앱 타깃의 Asset Catalog 색이라 토큰을 읽지 못합니다. 앱 안 스플래시의 brand 바탕과 어긋나면 실행
/// 화면에서 앱 첫 프레임으로 넘어갈 때 바탕색이 바뀌므로, 저장소의 색 파일을 직접 읽어 토큰과 같은지 확인합니다.
///
/// 시뮬레이터 테스트는 Mac의 파일을 읽을 수 있습니다.
@Suite("실행 화면 바탕색")
struct LaunchBackgroundColorTests {
    private static let colorSet = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "App/Manyak/Assets.xcassets/LaunchBackground.colorset/Contents.json")

    @Test("모든 모양의 실행 화면 바탕이 라이트와 다크의 brand 토큰과 같다")
    func matchesBrandToken() throws {
        let data = try Data(contentsOf: Self.colorSet)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(json["colors"] as? [[String: Any]])
        #expect(!entries.isEmpty)

        let brand = ManyakTheme.standard.colors.brand
        for scheme in [ColorScheme.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            let expected = brand.resolve(in: environment).description
            for entry in entries {
                let color = try #require(entry["color"] as? [String: Any])
                let components = try #require(color["components"] as? [String: String])
                #expect(color["color-space"] as? String == "srgb")
                #expect(try Self.hex(components) == expected)
            }
        }
    }

    /// `0x05`처럼 적힌 채널 값을 `#05A66BFF` 꼴로 바꿉니다.
    private static func hex(_ components: [String: String]) throws -> String {
        let channels = try ["red", "green", "blue"].map { key in
            let value = try #require(components[key])
            return try #require(UInt8(value.replacingOccurrences(of: "0x", with: ""), radix: 16))
        }
        let alphaText = try #require(components["alpha"])
        let alpha = try #require(Double(alphaText))
        return "#" + (channels + [UInt8((alpha * 255).rounded())]).map { String(format: "%02X", $0) }.joined()
    }
}
