#if DEBUG
    import Foundation

    /// 게스트 둘러보기와 로그인 계기(좋아요, 새 채팅)를 확인하는 응답입니다.
    extension DebugServer {
        /// 토큰 없는 요청에도 답하는 경로입니다. 나머지는 401이라, 게스트 화면이 회원 응답을 받아 통과한 것처럼 보이지 않습니다.
        static func answersWithoutToken(_ request: URLRequest, components: [String]) -> Bool {
            switch components.first {
            case "auth": return components.dropFirst().first != "me"
            case "notices", "credits", "app-version-policies", "feedbacks": return true
            case "stories":
                let isRead = request.httpMethod == "GET"
                return isRead && components.count <= 2 && components.last != "submissions"
            default: return false
            }
        }

        /// `/api/v1/` 뒤의 경로 조각입니다.
        static func components(of request: URLRequest) -> [String] {
            let parts = (request.url?.path() ?? "").split(separator: "/").map(String.init)
            return Array(parts.drop { $0 == "api" || $0 == "v1" })
        }

        /// 온보딩 목록, 임의 스토리의 상세, 좋아요와 채팅입니다. 여기서 답하지 않는 경로는 `nil`입니다.
        static func storyReply(to request: URLRequest, components: [String], in scenario: Scenario) -> Reply? {
            switch (request.httpMethod ?? "GET", components.count, components.first) {
            case ("GET", 1, "stories"),
                ("GET", 2, "stories") where components.last == "search":
                return memberData["/stories/explore"].map { Reply(body: $0) }
            case ("GET", 2, "stories") where memberData["/stories/\(components[1])"] == nil:
                return memberData["/stories/debug-cover"].map {
                    Reply(body: $0.replacing("debug-cover", with: components[1]))
                }
            case (_, 3, "stories") where components.last == "like":
                return Reply(status: 204)
            case ("POST", 1, "feedbacks"):
                return Reply(status: 201)
            case ("POST", 1, "chats"):
                return scenario == .chatError
                    ? Reply(status: 503, body: #"{"code":"SERVICE_UNAVAILABLE"}"#)
                    : Reply(body: #"{"id":"debug-chat"}"#)
            case ("GET", 2, "chats") where components.last != "models":
                return Reply(
                    body: #"{"id":"debug-chat","storyId":"debug-cover","storyTitle":"0호선","prologue":"막차의 문이 닫혔다.","#
                        + #""turns":[],"suggestedInputs":["주위를 둘러본다."]}"#
                )
            default:
                return nil
            }
        }
    }
#endif
