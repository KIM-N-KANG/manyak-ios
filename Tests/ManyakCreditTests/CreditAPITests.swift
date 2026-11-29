import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakCredit

@Suite("출석과 내역 요청")
struct CreditAPITests {
    @Test(
        "출석은 인증된 POST이고 지급과 이미 출석한 결과를 구분한다",
        arguments: [
            (#"{"rewarded":true,"amount":250,"balance":1480}"#, AttendanceResult.rewarded(amount: 250)),
            (#"{"rewarded":false,"amount":0,"balance":1480}"#, .alreadyAttended),
        ]
    )
    func claimsAttendance(body: String, expected: AttendanceResult) async throws {
        let stub = HTTPStub { _ in .json(body) }

        let result = try await CreditAPI(client: makeAuthorizedClient(stub)).claimAttendance()

        #expect(try result.get() == expected)
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://dev-api.manyak.app/api/v1/users/me/credits/attendance")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
    }

    @Test("정지 계정의 출석 403은 지급으로 처리하지 않는다")
    func suspendedAttendance() async throws {
        let stub = HTTPStub { _ in .json(#"{"status":403,"code":"FORBIDDEN"}"#, status: 403) }

        let result = try await CreditAPI(client: makeAuthorizedClient(stub)).claimAttendance()

        #expect(result.failure == .accountSuspended)
    }

    @Test("첫 페이지는 커서 없이, 다음 페이지는 받은 커서를 그대로 보내고 분류와 크기는 서버 기본값을 쓴다")
    func sendsCursorVerbatim() async throws {
        let stub = HTTPStub { _ in .json(#"{"items":[],"nextCursor":null}"#) }
        let api = CreditAPI(client: makeAuthorizedClient(stub))

        _ = try await api.transactions(after: nil)
        _ = try await api.transactions(after: CreditHistoryCursor("Zj1o+V3p/X=="))

        let urls = stub.requests.compactMap(\.url)
        #expect(urls.first?.absoluteString == "https://dev-api.manyak.app/api/v1/users/me/credits/transactions")
        let query = urls.last.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems
        #expect(query == [URLQueryItem(name: "cursor", value: "Zj1o+V3p/X==")])
    }

    @Test("내역 줄을 해석하고 모르는 사유와 분류가 와도 목록을 실패시키지 않는다")
    func decodesTransactions() async throws {
        let body = """
            {"items":[
              {"type":"SPEND","reason":"CHAT_TURN","amount":-20,"title":"달빛 아래의 약속","expiresAt":null,
               "createdAt":"2026-10-16T01:20:11.482913Z"},
              {"type":"EARN","reason":"ATTENDANCE_REWARD","amount":250,"title":null,
               "expiresAt":"2026-11-15T00:03:27Z","createdAt":"2026-10-16T00:03:27Z"},
              {"type":"EARN","reason":"ADMIN_GRANT","amount":100,"title":null,"expiresAt":null,
               "createdAt":"2026-10-16T00:00:00Z"},
              {"type":"ADJUST","reason":"ADMIN_REVOKE","amount":-30,"title":null,"expiresAt":null,
               "createdAt":"2026-10-16T00:00:00Z"}
            ],"nextCursor":"next-1"}
            """
        let stub = HTTPStub { _ in .json(body) }

        let page = try await CreditAPI(client: makeAuthorizedClient(stub)).transactions(after: nil).get()

        #expect(page.nextCursor == CreditHistoryCursor("next-1"))
        #expect(page.items.map(\.type) == [.spend, .earn, .earn, .spend])
        #expect(page.items.map(\.reason) == [.chatTurn, .attendanceReward, .unknown, .unknown])
        #expect(page.items.map(\.amount) == [20, 250, 100, 30])
        #expect(page.items.first?.title == "달빛 아래의 약속")
        #expect(page.items.first?.createdDateText == "2026-10-16")
        #expect(page.items.dropFirst().first?.expiryText == "2026-11-15 만료")
    }

    @Test("변조된 커서의 400은 실패로 돌려준다")
    func badCursor() async throws {
        let stub = HTTPStub { _ in .json(#"{"status":400,"code":"BAD_REQUEST"}"#, status: 400) }

        let result = try await CreditAPI(client: makeAuthorizedClient(stub))
            .transactions(after: CreditHistoryCursor("x"))

        #expect(result.failure == .server(status: 400, code: "BAD_REQUEST", requestId: nil))
    }
}
