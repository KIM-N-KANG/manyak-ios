#if DEBUG
    import Foundation
    import Synchronization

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
            if let reply = authorBlockReply(to: request, components: components) { return reply }
            if let reply = blockListReply(to: request, components: components) { return reply }
            switch (request.httpMethod ?? "GET", components.count, components.first) {
            case ("GET", 1, "stories"),
                ("GET", 2, "stories") where components.last == "search":
                return memberData["/stories/explore"].map { Reply(body: withoutBlockedStories($0)) }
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

        /// 차단한 스토리입니다. 고정 응답에는 작성자 식별자가 없어 스토리마다 작성자가 다른 것으로 봅니다.
        /// `-debugAuthorBlocked <스토리 ID>`로 처음부터 차단한 스토리 하나를 둡니다.
        private static let blockedStoryIds = Mutex<Set<String>>(
            Set([UserDefaults.standard.string(forKey: "debugAuthorBlocked")].compactMap(\.self))
        )

        /// 작성자 차단과 해제, 차단한 스토리의 상세, 목록과 채팅 시작입니다.
        /// `-debugAuthorNotBlockable YES`면 공식 계정처럼 차단을 거절합니다.
        private static func authorBlockReply(to request: URLRequest, components: [String]) -> Reply? {
            let blocked = Reply(status: 404, body: #"{"code":"AUTHOR_BLOCKED"}"#)
            switch (request.httpMethod ?? "GET", components.count, components.first) {
            case ("POST", 3, "stories") where components.last == "author-block":
                if UserDefaults.standard.bool(forKey: "debugAuthorNotBlockable") {
                    return Reply(status: 400, body: #"{"code":"AUTHOR_NOT_BLOCKABLE"}"#, delay: .milliseconds(600))
                }
                _ = blockedStoryIds.withLock { $0.insert(components[1]) }
                return Reply(
                    body:
                        #"{"blockId":"b1","nickname":"마냑","profileImageUrl":null,"blockedAt":"2026-12-22T00:00:00Z"}"#,
                    delay: .milliseconds(600)
                )
            case ("DELETE", 3, "stories") where components.last == "author-block":
                _ = blockedStoryIds.withLock { $0.remove(components[1]) }
                return Reply(status: 204, delay: .milliseconds(600))
            case ("GET", 2, "stories") where components[1] == "home" || components[1] == "explore":
                return memberData["/stories/\(components[1])"].map { Reply(body: withoutBlockedStories($0)) }
            case ("GET", 2, "stories"):
                let isBlocked = blockedStoryIds.withLock { $0.contains(components[1]) }
                return isBlocked ? blocked : nil
            case ("POST", 1, "chats"):
                return blockedStoryIds.withLock { $0.isEmpty } ? nil : blocked
            default:
                return nil
            }
        }

        /// 차단 목록과 해제입니다. `-debugBlockCount <수>`로 처음 항목 수를 정하며, 스토리 기준 차단과는 이어지지 않습니다.
        /// `-debugBlockFailure list|more|unblock`이면 첫 조회, 다음 페이지나 해제가 실패합니다.
        private static let blockIds = Mutex<[Int]>(
            Array(0..<(UserDefaults.standard.string(forKey: "debugBlockCount").flatMap { Int($0) } ?? 3))
        )

        private static func blockListReply(to request: URLRequest, components: [String]) -> Reply? {
            guard components.starts(with: ["users", "me", "blocks"]) else { return nil }
            let failure = UserDefaults.standard.string(forKey: "debugBlockFailure")
            let failed = Reply(status: 500, body: #"{"code":"INTERNAL_SERVER_ERROR"}"#, delay: .milliseconds(600))
            if request.httpMethod == "DELETE" {
                if failure == "unblock" { return failed }
                blockIds.withLock { ids in ids.removeAll { "b\($0)" == components.last } }
                return Reply(status: 204, delay: .milliseconds(600))
            }
            let cursor = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                .queryItems?.first { $0.name == "cursor" }?.value.flatMap(Int.init)
            if failure == (cursor == nil ? "list" : "more") { return failed }
            let rest = blockIds.withLock { $0.filter { $0 > cursor ?? -1 } }
            let page = rest.prefix(20)
            let names = ["밤의이야기꾼", "별", "열두글자까지되는긴닉네임"]
            let items = page.map { id in
                #"{"blockId":"b\#(id)","nickname":"\#(names[id % names.count])","profileImageUrl":null,"#
                    + #""blockedAt":"2026-12-22T16:00:00Z"}"#
            }
            let next = rest.count > page.count ? page.last.map { "\"\($0)\"" } ?? "null" : "null"
            return Reply(
                body: "{\"items\":[\(items.joined(separator: ","))],\"nextCursor\":\(next)}",
                delay: .milliseconds(600)
            )
        }

        /// 목록과 홈 섹션의 `items`에서 차단한 스토리를 뺍니다.
        private static func withoutBlockedStories(_ body: String) -> String {
            let ids = blockedStoryIds.withLock { $0 }
            guard !ids.isEmpty, let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)),
                let data = try? JSONSerialization.data(withJSONObject: filtered(json, excluding: ids))
            else { return body }
            return String(bytes: data, encoding: .utf8) ?? body
        }

        private static func filtered(_ json: Any, excluding ids: Set<String>) -> Any {
            guard var object = json as? [String: Any] else { return json }
            if let items = object["items"] as? [[String: Any]] {
                object["items"] = items.filter { !ids.contains($0["id"] as? String ?? "") }
            }
            if let sections = object["sections"] as? [Any] {
                object["sections"] = sections.map { filtered($0, excluding: ids) }
            }
            return object
        }
    }
#endif
