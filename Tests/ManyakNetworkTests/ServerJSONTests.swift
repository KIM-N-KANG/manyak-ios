import Foundation
import ManyakNetwork
import Testing

@Suite("서버 시각과 직렬화")
struct ServerJSONTests {
    @Test(
        "ISO 8601 UTC 시각을 소수 초 유무와 관계없이 해석한다",
        arguments: [
            ("2026-11-29T01:02:03Z", 0.0),
            ("2026-11-29T01:02:03.5Z", 0.5),
            ("2026-11-29T01:02:03.123Z", 0.123),
            ("2026-11-29T01:02:03.123456Z", 0.123456),
            ("2026-11-29T10:02:03+09:00", 0.0),
        ]
    )
    func parsesServerTime(text: String, fraction: Double) throws {
        let whole = try Date("2026-11-29T01:02:03Z", strategy: .iso8601)

        let parsed = try #require(ServerJSON.date(from: text))

        #expect(abs(parsed.timeIntervalSince(whole) - fraction) < 0.000_01)
    }

    @Test("시각이 아닌 값은 해석하지 않는다", arguments: ["", "2026-11-29", "yesterday", "2026-11-29T01:02:03"])
    func rejectsNonTime(text: String) {
        #expect(ServerJSON.date(from: text) == nil)
    }

    @Test("인코더가 쓴 시각을 디코더가 같은 값으로 읽는다")
    func roundTripsDates() throws {
        let item = Item(id: "a", createdAt: try Date("2026-11-29T01:02:03.250Z", strategy: .iso8601))

        let data = try ServerJSON.makeEncoder().encode(item)

        #expect(try ServerJSON.makeDecoder().decode(Item.self, from: data) == item)
        #expect(String(bytes: data, encoding: .utf8)?.contains("2026-11-29T01:02:03.250Z") == true)
    }
}
