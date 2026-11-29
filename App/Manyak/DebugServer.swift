#if DEBUG
    import Foundation
    import ManyakCommon
    import Synchronization

    /// 실제 제공자 로그인과 서버 없이 시작, 로그인, 동의와 로그아웃 흐름을 시뮬레이터에서 확인하는 Debug 전용 서버입니다.
    ///
    /// 실행 인자 `-debugServer <이름>`으로 켭니다. 이름은 `Scenario`의 원시 값입니다. 켜면 요청 계층의 모든 요청에
    /// 이 서버가 답하고 제공자 SDK 대신 고정 ID 토큰을 씁니다. 인자가 없으면 실제 서버로 보냅니다. 출시 빌드에는 없습니다.
    ///
    /// URLProtocol은 Sendable이 아니지만 URLSession이 한 요청의 객체를 차례로만 부르고,
    /// 이 클래스가 바꾸는 상태는 Mutex로 감싼 응답 작업 하나뿐입니다.
    final class DebugServer: URLProtocol, @unchecked Sendable {
        enum Scenario: String, Sendable {
            /// 새 계정이라 가입 동의를 받고 가입하면 동의가 끝난 회원입니다.
            case signup
            /// 가입 동의 시트의 가입 완료가 일시 실패합니다.
            case signupError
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
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            loading.withLock { $0 = task }
        }

        override func stopLoading() {
            loading.withLock { $0?.cancel() }
        }

        private struct Reply {
            var status = 200
            var body = ""
            var delay: Duration = .zero
        }

        private static func reply(to request: URLRequest, in scenario: Scenario) -> Reply {
            let path = request.url?.path() ?? ""
            let isPost = request.httpMethod == "POST"
            switch path {
            case let path where path.hasSuffix("/auth/social/complete"):
                return scenario == .signupError
                    ? Reply(status: 503, body: #"{"code":"SERVICE_UNAVAILABLE"}"#)
                    : Reply(body: tokens(isNewUser: true))
            case let path where path.contains("/auth/social/"):
                return Reply(body: scenario == .signup || scenario == .signupError ? consentRequired : completed)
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
        private static let memberData: [String: String] = [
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
