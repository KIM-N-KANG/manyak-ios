#if DEBUG
    import Foundation
    import ManyakCommon
    import Synchronization

    /// 실제 제공자 로그인과 서버 없이 시작, 로그인, 동의와 로그아웃 흐름을 시뮬레이터에서 확인하는 Debug 전용 서버입니다.
    ///
    /// 실행 인자 `-debugServer <이름>`으로 켭니다. 이름은 `Scenario`의 원시 값입니다. 켜면 요청 계층의 모든 요청에
    /// 이 서버가 답하고 제공자 SDK 대신 고정 ID 토큰을 씁니다. 인자가 없으면 실제 서버로 보냅니다. 출시 빌드에는 없습니다.
    final class DebugServer: URLProtocol {
        enum Scenario: String, Sendable {
            /// 새 계정이라 가입 동의를 받고 가입하면 동의가 끝난 회원입니다.
            case signup
            /// 가입 동의 시트의 가입 완료가 일시 실패합니다.
            case signupError
            /// 가입은 되지만 새 채팅 만들기가 실패합니다.
            case chatError
            /// 이미 가입한 회원입니다.
            case member
            /// 회원에게 처리방침 재동의가 필요합니다.
            case reconsent
            /// 회원 동의 조회가 5xx로 실패합니다.
            case consentError
            /// 회원 동의 조회가 4초 걸립니다.
            case slowConsent
            /// 이미 가입한 회원이고 로그아웃 정리의 등록 항목 하나가 처음 세 번 실패합니다.
            case cleanupError
            /// 저장된 세션의 토큰이 서버에서 만료돼 재발급도 401입니다.
            case expired

            static var launched: Scenario? {
                UserDefaults.standard.string(forKey: "debugServer").flatMap(Scenario.init(rawValue:))
            }
        }

        static let idToken = "debug-id-token"

        private static let scenario = Mutex<Scenario>(.member)

        static func install(_ scenario: Scenario, in configuration: URLSessionConfiguration) {
            self.scenario.withLock { $0 = scenario }
            configuration.protocolClasses = [DebugServer.self]
        }

        /// 실행 중에 답을 바꿉니다. 돌려주는 값은 바꾸기 전의 시나리오입니다.
        @discardableResult
        static func replaceScenario(with scenario: Scenario) -> Scenario {
            self.scenario.withLock { current in
                defer { current = scenario }
                return current
            }
        }

        /// 처음 세 번의 정리를 실패시켜 정리 실패 화면을 띄웁니다. 재시도는 성공합니다.
        struct FailingCleanup: UserScopedStore {
            private static let failures = Mutex(3)

            var storeName: String {
                "debug_failing_cleanup"
            }

            func clearUserData() async -> Bool {
                Self.failures.withLock { failures in
                    guard failures > 0 else { return true }
                    failures -= 1
                    return false
                }
            }
        }

        override static func canInit(with request: URLRequest) -> Bool {
            true
        }

        override static func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        private let loading = Mutex<Task<Void, Never>?>(nil)

        override func startLoading() {
            let request = request
            let scenario = Self.scenario.withLock { $0 }
            let loader = Loader(target: self)
            let task = Task {
                let reply = Self.reply(to: request, in: scenario)
                if reply.delay > .zero {
                    try? await Task.sleep(for: reply.delay)
                }
                guard !Task.isCancelled, let url = request.url,
                    let response = HTTPURLResponse(
                        url: url,
                        statusCode: reply.status,
                        httpVersion: "HTTP/1.1",
                        headerFields: ["Content-Type": "application/json"]
                    )
                else { return }
                let target = loader.target
                target.client?.urlProtocol(target, didReceive: response, cacheStoragePolicy: .notAllowed)
                target.client?.urlProtocol(target, didLoad: Data(reply.body.utf8))
                target.client?.urlProtocolDidFinishLoading(target)
            }
            loading.withLock { $0 = task }
        }

        /// URLProtocol은 Sendable 적합성을 쓸 수 없게 막아 두어 하위 클래스에 선언해도 무시됩니다(같은 모듈의 다른 하위 클래스와
        /// 함께 컴파일되면 오류가 납니다). URLSession이 한 요청의 객체를 차례로만 부르고 이 클래스가 바꾸는 상태는
        /// Mutex로 감싼 응답 작업 하나뿐이라, 응답 작업에 넘길 때만 상자로 감쌉니다.
        private struct Loader: @unchecked Sendable {
            let target: DebugServer
        }

        override func stopLoading() {
            loading.withLock { $0?.cancel() }
        }

        struct Reply {
            var status = 200
            var body = ""
            var delay: Duration = .zero
        }

        private static func reply(to request: URLRequest, in scenario: Scenario) -> Reply {
            let path = request.url?.path() ?? ""
            let isPost = request.httpMethod == "POST"
            let components = components(of: request)
            if request.value(forHTTPHeaderField: "Authorization") == nil,
                !answersWithoutToken(request, components: components)
            {
                return Reply(status: 401, body: #"{"code":"UNAUTHORIZED"}"#)
            }
            if let reply = storyReply(to: request, components: components, in: scenario) { return reply }
            switch path {
            case let path where path.hasSuffix("/auth/social/complete"):
                return scenario == .signupError
                    ? Reply(status: 503, body: #"{"code":"SERVICE_UNAVAILABLE"}"#)
                    : Reply(body: tokens(isNewUser: true))
            case let path where path.contains("/auth/social/"):
                return Reply(
                    body: [.signup, .signupError, .chatError].contains(scenario) ? consentRequired : completed
                )
            case let path where path.hasSuffix("/auth/token/refresh"):
                return scenario == .expired
                    ? Reply(status: 401, body: #"{"code":"UNAUTHORIZED"}"#) : Reply(body: tokens(isNewUser: false))
            case let path where path.hasSuffix("/auth/logout"):
                return Reply(status: 204)
            case let path where path.hasSuffix("/users/me/consents") && isPost:
                return Reply(body: consents(needingPrivacy: false))
            case let path where path.hasSuffix("/users/me/consents"):
                switch scenario {
                case .expired: return Reply(status: 401, body: #"{"code":"UNAUTHORIZED"}"#)
                case .reconsent: return Reply(body: consents(needingPrivacy: true))
                case .consentError: return Reply(status: 503, body: #"{"code":"SERVICE_UNAVAILABLE"}"#)
                case .slowConsent: return Reply(body: consents(needingPrivacy: false), delay: .seconds(4))
                default: return Reply(body: consents(needingPrivacy: false))
                }
            case let path where path.hasSuffix("/credits/policies"):
                return Reply(
                    body:
                        #"{"signupReward":300,"inviteReward":100,"inviteMonthlyCap":10,"attendanceReward":10,"storyCreationCost":50,"chatImageCost":10}"#
                )
            default:
                let body = memberData.first { path.hasSuffix($0.key) }?.value
                return body.map { Reply(body: $0) } ?? Reply(status: 404, body: #"{"code":"NOT_FOUND"}"#)
            }
        }

        /// 회원 화면이 읽는 조회의 고정 응답입니다. 탭과 하위 화면을 실제 서버 없이 그려 보는 데만 씁니다.
        static let memberData: [String: String] = [
            "/auth/me": #"{"id":"debug-member","nickname":"디버그","profileImageUrl":null,"#
                + #""profileThumbnailBase64":null,"linkedProviders":["KAKAO"],"creditBalance":120,"attendedToday":false}"#,
            "/notices": #"{"items":[{"noticeId":"n1","title":"서비스 점검 안내","tag":"MAINTENANCE","#
                + #""publishedAt":"2026-11-29T01:00:00Z"},{"noticeId":"n2","title":"새 기능 소개","tag":"UPDATE","#
                + #""publishedAt":"2026-10-01T01:00:00Z"}],"nextCursor":null}"#,
            "/notices/n1": #"{"noticeId":"n1","title":"서비스 점검 안내","tag":"MAINTENANCE","body":"점검 시간\n오전 2시부터 4시까지","#
                + #""publishedAt":"2026-11-29T01:00:00Z","updatedAt":"2026-11-30T01:00:00Z"}"#,
            "/users/me/push-settings": #"{"servicePush":true,"marketingPush":true,"marketingNightPush":false}"#,
            "/users/me/notifications/unread-count": #"{"total":2,"news":1,"activity":1}"#,
            "/users/me/notifications": #"{"items":[{"notificationId":"a1","category":"NEWS","type":"NOTICE","#
                + #""title":"서비스 점검 안내","body":"오전 2시부터 4시까지 점검해요","deepLink":"https://manyak.app/notices/n1","#
                + #""noticeId":"n1","noticeTag":"MAINTENANCE","createdAt":"2026-11-29T19:00:00Z","readAt":null},"#
                + #"{"notificationId":"a2","category":"NEWS","type":"PROMOTION","title":"이벤트 소식","body":"","#
                + #""createdAt":"2026-11-20T01:00:00Z","readAt":"2026-11-21T01:00:00Z"}],"nextCursor":null}"#,
            "/users/me/personas": #"[{"id":"p1","name":"나그네","description":"여행을 좋아하는 대학생"}]"#,
            "/users/me/invite": #"{"inviteCode":"DEBUG123","monthlyRewardCount":1,"monthlyRewardLimit":10}"#,
            "/users/me/trials": #"{"chatTurn":{"used":0,"limit":5},"chatImage":{"used":0,"limit":3},"#
                + #""storyCreation":{"used":0,"limit":1},"storylineGeneration":{"used":0,"limit":3}}"#,
            "/users/me/credits/transactions": #"{"items":[{"type":"EARN","reason":"ATTENDANCE_REWARD","amount":10,"#
                + #""title":null,"expiresAt":null,"createdAt":"2026-11-29T09:00:00Z"}],"nextCursor":null}"#,
            "/users/me/stories": #"[{"id":"st1","title":"비 오는 날의 탐정 사무소","thumbnailUrlSm":null,"#
                + #""oneLineIntro":"사라진 고양이를 찾는 의뢰","genres":["추리","일상"],"likeCount":12,"turnCount":340,"#
                + #""createdAt":"2026-11-20T03:00:00Z","visibility":"PUBLIC","isOriginal":false},"#
                + #"{"id":"st2","title":"별을 삼킨 마법사","thumbnailUrlSm":null,"oneLineIntro":"","genres":["판타지"],"#
                + #""likeCount":0,"turnCount":5,"createdAt":"2026-11-10T03:00:00Z","visibility":"PRIVATE","isOriginal":false}]"#,
            "/stories/submissions": #"[{"submissionId":"sub1","kind":"CREATE","status":"REJECTED","storyId":null,"#
                + #""createdAt":"2026-11-28T03:00:00Z","payload":{"title":"검수에 걸린 이야기"},"#
                + #""issues":[{"path":"title"},{"path":"world"}],"imageErrors":[],"errorCode":null},"#
                + #"{"submissionId":"sub2","kind":"CREATE","status":"PENDING","storyId":null,"#
                + #""createdAt":"2026-11-29T03:00:00Z","payload":{"title":""},"issues":[],"imageErrors":[]}]"#,
            "/stories/simple/tags": #"[{"id":101,"name":"다정한","category":"PROTAGONIST"},"#
                + #"{"id":102,"name":"냉소적인","category":"PROTAGONIST"},{"id":103,"name":"비밀이 많은","category":"PROTAGONIST"},"#
                + #"{"id":104,"name":"천재","category":"PROTAGONIST"},{"id":201,"name":"수상한","category":"SUPPORTING_CHARACTER"},"#
                + #"{"id":202,"name":"든든한","category":"SUPPORTING_CHARACTER"}]"#,
            "/stories/genres": #"{"genres":[{"id":1,"name":"로맨스"},{"id":2,"name":"판타지"},{"id":3,"name":"미스터리"},"#
                + #"{"id":4,"name":"괴담"},{"id":5,"name":"무협"},{"id":6,"name":"타임루프"},{"id":7,"name":"생존"}],"#
                + #""featuredGenres":[{"id":1,"name":"로맨스"},{"id":2,"name":"판타지"},{"id":3,"name":"미스터리"},"#
                + #"{"id":4,"name":"괴담"}]}"#,
            // 홈 탭 섹션입니다. 막대 아래로 스크롤되는 모양을 캡처하는 데만 씁니다. dev 공개 응답의 오리지널 스토리를 줄였고
            // 표지 주소는 응답 그대로라 dev와 운영 CDN이 섞여 있습니다. 카드를 누르면 모두 `debug-cover`의 상세가 나옵니다.
            "/stories/home": #"{"sections":[{"id":"f938c025-8adf-4d8d-b66f-c3fe815495fe","n"#
                + #"ame":"처음이라면, 이 스토리부터","items":[{"id":"cca6358a-0ef3-4709-88d1-100b9faeeca8","isOriginal":true,""#
                + #"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/cca6358a-0ef3-4709-88d1-100b9f"#
                + #"aeeca8_6af3bd83.webp","title":"0호선","oneLineIntro":"자정을 넘긴 막차가 존재하지 않는 노선 0호선으로 미끄러지고, 살아서 내",""#
                + #"genres":["탈출물"],"turnCount":347,"likeCount":1},{"id":"8c47cd4a-9b41-4f06-9adf-d5ea80b6fae0","is"#
                + #"Original":true,"thumbnailUrlSm":"https://cdn.manyak.app/thumbnails/thumb_0057_sm.png","title":""#
                + #"연애는 대학 가서","oneLineIntro":"'연애는 대학 가서'가 신조인 내신 지킴이 옆자리에, 전교에서 제일 시끄","genres":["학원 로맨스"],"turnC"#
                + #"ount":89,"likeCount":1},{"id":"4c6243da-ddca-418a-8fbb-b62b175175c7","isOriginal":true,"thumbna"#
                + #"ilUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/4c6243da-ddca-418a-8fbb-b62b175175c7_"#
                + #"19cb9321.webp","title":"대공님, 계약 위반입니다","oneLineIntro":"빚더미 백작가의 장녀가 얼음 대공과 1년짜리 계약 결혼을 맺으며 시작되는"#
                + #"","genres":["로맨스 판타지"],"turnCount":57,"likeCount":0}]},{"id":"b190e961-ef1d-4797-97c8-c2a3edd73"#
                + #"c0b","name":"마냑 오리지널 스토리","items":[{"id":"cca6358a-0ef3-4709-88d1-100b9faeeca8","isOriginal":tr"#
                + #"ue,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/cca6358a-0ef3-4709-88d1-10"#
                + #"0b9faeeca8_6af3bd83.webp","title":"0호선","oneLineIntro":"자정을 넘긴 막차가 존재하지 않는 노선 0호선으로 미끄러지고, 살아서 "#
                + #"내","genres":["탈출물"],"turnCount":347,"likeCount":1},{"id":"8c47cd4a-9b41-4f06-9adf-d5ea80b6fae0""#
                + #","isOriginal":true,"thumbnailUrlSm":"https://cdn.manyak.app/thumbnails/thumb_0057_sm.png","titl"#
                + #"e":"연애는 대학 가서","oneLineIntro":"'연애는 대학 가서'가 신조인 내신 지킴이 옆자리에, 전교에서 제일 시끄","genres":["학원 로맨스"],"t"#
                + #"urnCount":89,"likeCount":1},{"id":"4c6243da-ddca-418a-8fbb-b62b175175c7","isOriginal":true,"thu"#
                + #"mbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/4c6243da-ddca-418a-8fbb-b62b17517"#
                + #"5c7_19cb9321.webp","title":"대공님, 계약 위반입니다","oneLineIntro":"빚더미 백작가의 장녀가 얼음 대공과 1년짜리 계약 결혼을 맺으며 "#
                + #"시작되는","genres":["로맨스 판타지"],"turnCount":57,"likeCount":0}]},{"id":"e6e83df9-c572-468d-9efc-51bf8"#
                + #"f60a96b","name":"설렘과 집착 사이","items":[{"id":"8c47cd4a-9b41-4f06-9adf-d5ea80b6fae0","isOriginal":"#
                + #"true,"thumbnailUrlSm":"https://cdn.manyak.app/thumbnails/thumb_0057_sm.png","title":"연애는 대학 가서""#
                + #","oneLineIntro":"'연애는 대학 가서'가 신조인 내신 지킴이 옆자리에, 전교에서 제일 시끄","genres":["학원 로맨스"],"turnCount":89,""#
                + #"likeCount":1},{"id":"4c6243da-ddca-418a-8fbb-b62b175175c7","isOriginal":true,"thumbnailUrlSm":""#
                + #"https://dev-cdn.manyak.app/thumbnails/originals/4c6243da-ddca-418a-8fbb-b62b175175c7_19cb9321.w"#
                + #"ebp","title":"대공님, 계약 위반입니다","oneLineIntro":"빚더미 백작가의 장녀가 얼음 대공과 1년짜리 계약 결혼을 맺으며 시작되는","genres""#
                + #":["로맨스 판타지"],"turnCount":57,"likeCount":0},{"id":"82993e49-ba7d-5d64-9369-3318b5f6f0ba","isOrig"#
                + #"inal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/82993e49-ba7d-5d64"#
                + #"-9369-3318b5f6f0ba_99e3928e.webp","title":"그건 반칙이지 말입니다","oneLineIntro":"입대는 의무라지만, 잘생긴 선임 둘 중 "#
                + #"하나를 고르는 훈련은 받은 적 없","genres":["군대 로맨스"],"turnCount":19,"likeCount":0}]},{"id":"e0c2149c-3e11-40"#
                + #"f2-8255-4fdf88d9a623","name":"판타지와 미스터리 속으로","items":[{"id":"cca6358a-0ef3-4709-88d1-100b9faeec"#
                + #"a8","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/cca6358"#
                + #"a-0ef3-4709-88d1-100b9faeeca8_6af3bd83.webp","title":"0호선","oneLineIntro":"자정을 넘긴 막차가 존재하지 않는 노"#
                + #"선 0호선으로 미끄러지고, 살아서 내","genres":["탈출물"],"turnCount":347,"likeCount":1},{"id":"4e1e035f-169f-5f44"#
                + #"-87eb-87c614bf5978","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/o"#
                + #"riginals/4e1e035f-169f-5f44-87eb-87c614bf5978_12c25008.webp","title":"백룸: 미귀환","oneLineIntro":""#
                + #"문을 닫으면 살 수 있다는데, 아직 문밖에서 일행이 부르고 있다.","genres":["탈출물"],"turnCount":21,"likeCount":1},{"id":"8bb"#
                + #"87e23-63a4-4d37-b030-268b18c6d7eb","isOriginal":true,"thumbnailUrlSm":"https://cdn.manyak.app/t"#
                + #"humbnails/thumb_0056_sm.png","title":"유운잔검기","oneLineIntro":"몰살당한 검가의 마지막 생존자가 표국 짐꾼으로 숨어 살며, 십"#
                + #" 년 전 가","genres":["무협"],"turnCount":27,"likeCount":2}]}]}"#,
            // 탐색 탭 첫 페이지입니다. 홈 섹션과 같은 용도와 제약이고 오리지널 여섯 편을 두 번 싣습니다.
            // 경로 끝으로만 고르므로 장르와 정렬 조건을 바꿔도 같은 목록입니다.
            "/stories/explore": #"{"items":[{"id":"e26a83c8-a920-5e6d-bd24-63543b0082d6","isOr"#
                + #"iginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/e26a83c8-a920-5e"#
                + #"6d-bd24-63543b0082d6_a893917f.webp","title":"철거 예정인 남자","oneLineIntro":"5년 동안 살던 아파트가 사람의 모습으로 "#
                + #"나타나 그 아파트를 부수려는 내","genres":["인외 로맨스"],"turnCount":0,"likeCount":0},{"id":"4e1e035f-169f-5f44-8"#
                + #"7eb-87c614bf5978","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/ori"#
                + #"ginals/4e1e035f-169f-5f44-87eb-87c614bf5978_12c25008.webp","title":"백룸: 미귀환","oneLineIntro":"문을"#
                + #" 닫으면 살 수 있다는데, 아직 문밖에서 일행이 부르고 있다.","genres":["탈출물"],"turnCount":21,"likeCount":1},{"id":"8c47c"#
                + #"d4a-9b41-4f06-9adf-d5ea80b6fae0","isOriginal":true,"thumbnailUrlSm":"https://cdn.manyak.app/thu"#
                + #"mbnails/thumb_0057_sm.png","title":"연애는 대학 가서","oneLineIntro":"'연애는 대학 가서'가 신조인 내신 지킴이 옆자리에, 전교"#
                + #"에서 제일 시끄","genres":["학원 로맨스"],"turnCount":89,"likeCount":1},{"id":"82993e49-ba7d-5d64-9369-3318"#
                + #"b5f6f0ba","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/8"#
                + #"2993e49-ba7d-5d64-9369-3318b5f6f0ba_99e3928e.webp","title":"그건 반칙이지 말입니다","oneLineIntro":"입대는 의"#
                + #"무라지만, 잘생긴 선임 둘 중 하나를 고르는 훈련은 받은 적 없","genres":["군대 로맨스"],"turnCount":19,"likeCount":0},{"id":"1"#
                + #"8bf47f9-1cf6-50a2-bae5-b4fcc531b0ec","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak"#
                + #".app/thumbnails/originals/18bf47f9-1cf6-50a2-bae5-b4fcc531b0ec_f270561a.webp","title":"고려에서 카드 "#
                + #"되나요","oneLineIntro":"","genres":["타임슬립 코미디"],"turnCount":0,"likeCount":0},{"id":"cca6358a-0ef3-"#
                + #"4709-88d1-100b9faeeca8","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnai"#
                + #"ls/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83.webp","title":"0호선","oneLineIntro":""#
                + #"자정을 넘긴 막차가 존재하지 않는 노선 0호선으로 미끄러지고, 살아서 내","genres":["탈출물"],"turnCount":347,"likeCount":1},{"id""#
                + #":"e26a83c8-a920-5e6d-bd24-63543b0082d6-2","isOriginal":true,"thumbnailUrlSm":"https://dev-cdn.m"#
                + #"anyak.app/thumbnails/originals/e26a83c8-a920-5e6d-bd24-63543b0082d6_a893917f.webp","title":"철거 "#
                + #"예정인 남자","oneLineIntro":"5년 동안 살던 아파트가 사람의 모습으로 나타나 그 아파트를 부수려는 내","genres":["인외 로맨스"],"turnCoun"#
                + #"t":0,"likeCount":0},{"id":"4e1e035f-169f-5f44-87eb-87c614bf5978-2","isOriginal":true,"thumbnail"#
                + #"UrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/4e1e035f-169f-5f44-87eb-87c614bf5978_12"#
                + #"c25008.webp","title":"백룸: 미귀환","oneLineIntro":"문을 닫으면 살 수 있다는데, 아직 문밖에서 일행이 부르고 있다.","genres":["#
                + #""탈출물"],"turnCount":21,"likeCount":1},{"id":"8c47cd4a-9b41-4f06-9adf-d5ea80b6fae0-2","isOriginal"#
                + #"":true,"thumbnailUrlSm":"https://cdn.manyak.app/thumbnails/thumb_0057_sm.png","title":"연애는 대학 가"#
                + #"서","oneLineIntro":"'연애는 대학 가서'가 신조인 내신 지킴이 옆자리에, 전교에서 제일 시끄","genres":["학원 로맨스"],"turnCount":89"#
                + #","likeCount":1},{"id":"82993e49-ba7d-5d64-9369-3318b5f6f0ba-2","isOriginal":true,"thumbnailUrlS"#
                + #"m":"https://dev-cdn.manyak.app/thumbnails/originals/82993e49-ba7d-5d64-9369-3318b5f6f0ba_99e392"#
                + #"8e.webp","title":"그건 반칙이지 말입니다","oneLineIntro":"입대는 의무라지만, 잘생긴 선임 둘 중 하나를 고르는 훈련은 받은 적 없","genr"#
                + #"es":["군대 로맨스"],"turnCount":19,"likeCount":0},{"id":"18bf47f9-1cf6-50a2-bae5-b4fcc531b0ec-2","is"#
                + #"Original":true,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/18bf47f9-1cf6-"#
                + #"50a2-bae5-b4fcc531b0ec_f270561a.webp","title":"고려에서 카드 되나요","oneLineIntro":"","genres":["타임슬립 코"#
                + #"미디"],"turnCount":0,"likeCount":0},{"id":"cca6358a-0ef3-4709-88d1-100b9faeeca8-2","isOriginal":t"#
                + #"rue,"thumbnailUrlSm":"https://dev-cdn.manyak.app/thumbnails/originals/cca6358a-0ef3-4709-88d1-1"#
                + #"00b9faeeca8_6af3bd83.webp","title":"0호선","oneLineIntro":"자정을 넘긴 막차가 존재하지 않는 노선 0호선으로 미끄러지고, 살아서"#
                + #" 내","genres":["탈출물"],"turnCount":347,"likeCount":1}],"nextCursor":null}"#,
            // 표지가 있는 스토리 상세입니다. `-debugServer member -debugShell YES -debugShellRoute storyDetail:debug-cover`로 엽니다.
            "/stories/debug-cover": #"{"id":"debug-cover","thumbnailUrl":"https://dev-cdn.manyak.a"#
                + #"pp/thumbnails/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83.webp","title":"0호선","oneL"#
                + #"ineIntro":"자정을 넘긴 막차가 존재하지 않는 노선 0호선으로 미끄러지고, 살아서 내리려면 안내방송의 규칙을 지켜야 하는 탈출물.","description":"야근"#
                + #"을 끝내고 탄 막차에서 잠들었다. 깨어 보니 시계는 멈췄고, 노선도에는 존재하지 않는 번호 0이 떠 있다.\n\n역을 지날수록 안내방송의 규칙은 늘어나고, 열린 문 너머에"#
                + #"는 돌아가고 싶은 풍경이 기다린다.\n\n규칙을 어기면 사라지지만, 지키기만 해서는 내릴 수 없는 열차. 살아서 돌아갈 방법을 찾아야 한다.","genres":["탈출물""#
                + #"],"hashtags":[],"author":{"id":null,"nickname":"마냑","profileImageUrl":"https://api.manyak.app/p"#
                + #"rofile-presets/manyak-official.png"},"turnCount":347,"likeCount":1,"isOwner":false,"isLiked":fa"#
                + #"lse,"startSettings":[{"id":"debug-start","name":"멈춘 시계의 열차","prologue":"*밤 열두 시 사십 분, 막차의 빈자리에 "#
                + #"앉은 뒤로 기억이 끊겼다.*","startSituation":"야근 뒤 탄 막차에서 눈을 뜨니, 노선도에는 존재하지 않는 번호 0이 떠 있다. 휴대전화는 전파를 잡지 못하"#
                + #"고, 시계는 12시 44분에 멈췄다.\n\n첫 안내방송이 세 규칙을 알렸다. 열차는 아직 달리고, 종착까지 아홉 역이 남았다. 객차에는 나까지 다섯 명. 아직 서로의 이름"#
                + #"도 모른다.\n\n교복 입은 학생이 표가 있는지 묻는다. 간호사 복장의 여자는 가방을 뒤지고, 청년은 방송을 받아 적는다. 넥타이 차림 회사원만 눈을 감고 있다. 누구도 "#
                + #"표를 꺼내지 않았다. 내 주머니에도 교통카드뿐이다.\n\n[[https://dev-cdn.manyak.app/scenes/originals/cca6358a-0ef3-470"#
                + #"9-88d1-100b9faeeca8/03-시작상황1-학생의표질문_b42a8c00.webp]]","suggestedInputs":["*좌석에 앉은 채 주머니와 가방을 뒤져 "#
                + #"소지품을 무릎 위에 놓는다.* 저도 교통카드뿐이에요. 여기서 말하는 표는 따로 있나요?"],"endings":[{"name":"첫차","requirement":{"minT"#
                + #"urns":28,"achievementCondition":"승객 다섯 명 모두와 새벽역에서 내린다."},"epilogue":"멈췄던 시계가 다시 간다."}]}],"visi"#
                + #"bility":"PUBLIC","status":"PUBLISHED","lorebooks":[],"mainEvents":[{"name":"첫 사건과 세 규칙","descri"#
                + #"ption":"첫 정차 전, 종착까지 아홉 역이 남고 승객 다섯 명과 첫 규칙 세 개가 모두 유지된 상태에서 선택한 시작 설정의 첫 사건을 마주한다.\n\n멈춘 시계의 열"#
                + #"차에서는 ","keySentence":"정수현이 선택한 시작 설정에서 승객과 정보를 나누거나, 창문 현상에 대응","sortOrder":1},{"name":"내리고 싶은 "#
                + #"역","description":"첫 사건에 대응한 뒤 맞는 첫 정차에서, 열린 문 너머 승강장이 집 앞 골목처럼 보인다.\n\n전광판의 정차역 이름과 승강장의 역명판이 미"#
                + #"묘하게 다르다. 처음 함께 ","keySentence":"정수현이 열린 문 밖 풍경과 역 이름을 확인하거나 내리려는 승객에게 대응","sortOrder":2},{"name"#
                + #"":"새로 탄 승객","description":"중간 정차에서 누군가 열차에 오른다. 처음의 다섯 승객과 구분되는 새 탑승자로, 시작 전에 누군가 사라졌다는 전제를 붙이지"#
                + #" 않는다.\n\n행색은 평범한 승객인데, 멈","keySentence":"정수현이 새로 탄 승객의 정체를 의심하거나 기록과 답변을 대조해 가려낼 ","sortOrder":"#
                + #"3}],"characters":[{"name":"오만수","imageUrl":"https://dev-cdn.manyak.app/characters/originals/cca"#
                + #"6358a-0ef3-4709-88d1-100b9faeeca8/오만수_561c77ff.webp","description":"규칙이 나오기도 전에 자세를 고쳐 앉는 40대 회"#
                + #"사원. 품속의 낡은 수첩에는 탑승 횟수를 센 표시가 27개다"},{"name":"서지안","imageUrl":"https://dev-cdn.manyak.app/charac"#
                + #"ters/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/서지안_3ec18b5c.webp","description":"야간 근무를 마치"#
                + #"고 귀가하던 간호사. 자신도 겁이 나지만, 비명이 터지면 다친 사람의 맥부터 짚고 짧게 숨 "}],"reachedEndings":[],"createdAt":"2026-08"#
                + #"-25T06:40:58.719389Z"}"#,
            "/users/me/story-drafts": #"[{"kind":"DRAFT","draftId":"draft-simple","mode":"SIMPLE","#
                + #""stage":"STORY_DRAFT","version":2,"title":null,"oneLineIntro":"폐교에 남은 마지막 학생이 밤마다 듣는 종소리","#
                + #""thumbnailUrl":null,"createdAt":"2026-11-29T05:00:00Z"},{"kind":"DRAFT","draftId":"draft-general","#
                + #""mode":"GENERAL","stage":"GENERAL_DRAFT","version":1,"title":"바다 아래 도서관","oneLineIntro":null,"#
                + #""thumbnailUrl":null,"createdAt":"2026-11-27T05:00:00Z"}]"#,
        ]

        private static func tokens(isNewUser: Bool) -> String {
            #"{"accessToken":"debug-access","refreshToken":"debug-refresh","expiresIn":1800,"tokenType":"Bearer","isNewUser":"#
                + "\(isNewUser)}"
        }

        private static var completed: String {
            #"{"status":"COMPLETED","token":"# + tokens(isNewUser: false) + "}"
        }

        private static let consentRequired = #"""
            {"status":"CONSENT_REQUIRED","consentToken":"debug-consent","consents":{
            "age14":{"requiredVersion":"1","needsConsent":true},
            "terms":{"requiredVersion":"v1.4","needsConsent":true},
            "privacy":{"requiredVersion":"v1.8","needsConsent":true}}}
            """#

        private static func consents(needingPrivacy: Bool) -> String {
            #"{"age14":{"requiredVersion":"1","needsConsent":false},"terms":{"requiredVersion":"v1.4","needsConsent":false},"#
                + #""privacy":{"requiredVersion":"v1.9","needsConsent":\#(needingPrivacy)}}"#
        }
    }
#endif
