import Foundation
import ManyakNavigation
import ManyakTesting
import Testing

@testable import ManyakLegal

@Suite("법적 문서 주소와 이동 규칙")
struct LegalDocumentLinksTests {
    private let links = LegalDocumentLinks(infoDictionary: ["ManyakWebURL": "https://manyak.app"])

    @Test("설정된 웹 주소의 문서 경로를 연다")
    func documentURLs() throws {
        let links = try #require(links)
        #expect(links.url(for: .terms).absoluteString == "https://manyak.app/terms")
        #expect(links.url(for: .privacy).absoluteString == "https://manyak.app/privacy")
    }

    @Test("웹 주소가 없거나 주소가 아니면 만들지 않는다", arguments: [[:], ["ManyakWebURL": ""], ["ManyakWebURL": "manyak"]])
    func invalidConfiguration(info: [String: String]) {
        #expect(LegalDocumentLinks(infoDictionary: info) == nil)
    }

    @Test(
        "같은 호스트의 HTTPS 문서만 화면 안에서 열고 외부 웹은 브라우저로, 나머지는 막는다",
        arguments: [
            ("https://manyak.app/terms", LegalNavigation.document),
            ("https://MANYAK.app/privacy/", .document),
            ("https://manyak.app/privacy#section-3", .document),
            ("https://manyak.app/", .blocked),
            ("https://manyak.app/explore", .blocked),
            ("http://manyak.app/terms", .blocked),
            ("https://manyak.app:8443/terms", .blocked),
            ("https://user@manyak.app/terms", .blocked),
            ("https://www.ftc.go.kr/bizCommPop.do", .external),
            ("http://example.com/", .external),
            ("mailto:help@manyak.app", .blocked),
            ("tel:0212345678", .blocked),
            ("javascript:alert(1)", .blocked),
            ("manyak://story/1", .blocked),
        ]
    )
    func navigation(url: String, expected: LegalNavigation) throws {
        let links = try #require(links)
        #expect(links.navigation(to: try #require(URL(string: url))) == expected)
    }
}

@MainActor
@Suite("법적 문서 화면 Store")
struct LegalDocumentStoreTests {
    @Test("진입 이벤트는 문서마다 한 번만 보낸다")
    func viewEventOnce() async {
        let analytics = AnalyticsLog()
        let store = LegalDocumentStore(document: .privacy, analytics: analytics)

        store.send(.appeared)
        store.send(.appeared)
        store.send(.pageFinished)

        #expect(await waitUntil { !store.state.isLoading })
        #expect(analytics.events.map(\.name) == ["client_privacy_viewed"])
    }

    @Test("실패 뒤 재시도는 다시 읽게 한다")
    func retryReloads() async {
        let store = LegalDocumentStore(document: .terms, analytics: AnalyticsLog())

        store.send(.pageFailed)
        #expect(await waitUntil { store.state.hasError })
        store.send(.retry)

        #expect(await waitUntil { store.state.reloadToken == 1 })
        #expect(store.state.isLoading)
        #expect(!store.state.hasError)
    }
}
