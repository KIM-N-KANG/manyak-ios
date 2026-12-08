import ManyakCommon
import Testing

@testable import ManyakAnalytics

@Suite("기기 ID 주입과 이벤트 순서")
struct AnalyticsIdentityTests {
    @Test("기기 ID를 넣기 전의 이벤트와 사용자 속성은 SDK에 가지 않고, 넣으면 그 기기 ID로 SDK를 만든 뒤 순서대로 보낸다")
    func queuesUntilDeviceId() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.track(AnalyticsEvent("client_login_viewed"))
        analytics.setUserPropertiesOnce(["first_platform": "ios"])
        analytics.track(AnalyticsEvent("client_login_googleButton_clicked"))

        #expect(!log.calls.contains { $0.isAmplitude })

        analytics.setDeviceId("device-1")
        analytics.track(AnalyticsEvent("client_storyList_viewed"))

        #expect(
            log.calls.filter(\.isAmplitude) == [
                .amplitudeCreated(deviceId: "device-1", userId: nil),
                .amplitudeTrack(
                    "client_login_viewed",
                    ["screen_name": "login", "is_logged_in": false]
                ),
                .amplitudeSetOnce(["first_platform": "ios"]),
                .amplitudeTrack(
                    "client_login_googleButton_clicked",
                    ["screen_name": "login", "is_logged_in": false]
                ),
                .amplitudeTrack(
                    "client_storyList_viewed",
                    ["screen_name": "storyList", "is_logged_in": false]
                ),
            ]
        )
    }

    @Test("기기 ID를 넣기 전에 연결한 회원은 SDK를 만들 때 함께 넘겨 첫 자동 이벤트부터 붙게 한다")
    func passesEarlyUserToCreation() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.identify(userId: "member-1")
        analytics.setDeviceId("device-1")

        #expect(log.calls.first(where: \.isAmplitude) == .amplitudeCreated(deviceId: "device-1", userId: "member-1"))
        #expect(log.calls.contains(.crashlyticsSetUserId("member-1")))
    }

    @Test("SDK를 만들기 전에 로그아웃했으면 만든 직후 사용자를 해제해 SDK가 저장한 이전 회원을 되살리지 않는다")
    func clearsPersistedUserWhenLoggedOutBeforeCreation() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.beginDeviceIdChange()
        analytics.setDeviceId("device-2")

        #expect(
            log.calls.filter { $0.isAmplitude } == [
                .amplitudeCreated(deviceId: "device-2", userId: nil),
                .amplitudeSetUserId(nil),
            ]
        )
    }

    @Test("이번 실행에서 사용자를 정하기 전에는 SDK가 저장한 사용자를 건드리지 않는다")
    func keepsPersistedUserUntilDecided() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.setDeviceId("device-1")

        #expect(log.calls.filter { $0.isAmplitude } == [.amplitudeCreated(deviceId: "device-1", userId: nil)])
    }

    @Test("로그인 뒤 이벤트에 is_logged_in과 user_id를 붙이고 Crashlytics에는 공개 ID만 넣는다")
    func identifiesMember() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)
        analytics.setDeviceId("device-1")

        analytics.identify(userId: "member-1")
        analytics.track(AnalyticsEvent("client_storyDetail_viewed", ["story_id": "story-1"]))

        #expect(log.calls.contains(.amplitudeSetUserId("member-1")))
        #expect(log.calls.contains(.crashlyticsSetUserId("member-1")))
        #expect(!log.calls.contains(.crashlyticsSetUserId("device-1")))
        #expect(
            log.trackedEvents.last?.properties == [
                "story_id": "story-1",
                "screen_name": "storyDetail",
                "is_logged_in": true,
                "user_id": "member-1",
            ]
        )
    }

    @Test("로그아웃은 발행을 막고 두 SDK의 사용자를 해제한 뒤, 새 기기 ID를 넣어야 쌓인 이벤트를 새 기기 ID로 보낸다")
    func logoutReplacesIdentity() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)
        analytics.setDeviceId("device-1")
        analytics.identify(userId: "member-1")
        analytics.track(AnalyticsEvent("client_account_logoutButton_clicked"))
        let beforeLogout = log.calls.count

        analytics.beginDeviceIdChange()
        analytics.track(AnalyticsEvent("client_login_viewed"))
        let whileChanging = Array(log.calls[beforeLogout...])
        analytics.setDeviceId("device-2")

        #expect(log.trackedEvents.first?.properties["user_id"] == "member-1")
        #expect(whileChanging.filter(\.isAmplitude) == [.amplitudeSetUserId(nil)])
        #expect(whileChanging.contains(.crashlyticsSetUserId(nil)))
        #expect(
            Array(log.calls[(beforeLogout + whileChanging.count)...]).filter(\.isAmplitude) == [
                .amplitudeSetDeviceId("device-2"),
                .amplitudeTrack("client_login_viewed", ["screen_name": "login", "is_logged_in": false]),
            ]
        )
    }

    @Test("Amplitude 키가 없으면 SDK를 만들지 않고 이벤트를 보내지 않으며 세션도 없다")
    func noKeyNoSDK() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log, hasAmplitudeKey: false)

        analytics.setDeviceId("device-1")
        analytics.identify(userId: "member-1")
        analytics.track(AnalyticsEvent("client_storyList_viewed"))

        #expect(!log.calls.contains { $0.isAmplitude })
        #expect(analytics.currentSessionId() == nil)
        #expect(log.crashlyticsLogs == ["screen storyList", "event client_storyList_viewed"])
    }

    @Test(
        "세션 ID는 SDK가 있고 음수가 아닐 때만 돌려준다",
        arguments: [(Int64(1_700_000_000_000), Int64?(1_700_000_000_000)), (0, 0), (-1, nil)]
    )
    func sessionId(sdkValue: Int64, expected: Int64?) {
        let analytics = Analytics.fake(log: SDKCallLog(), sessionId: sdkValue)
        #expect(analytics.currentSessionId() == nil)

        analytics.setDeviceId("device-1")

        #expect(analytics.currentSessionId() == expected)
    }

    @Test("SessionIdAccess로 요청 계층에 연결한다")
    func conformsToSessionIdAccess() {
        let analytics = Analytics.fake(log: SDKCallLog())
        analytics.setDeviceId("device-1")
        let access: any SessionIdAccess = analytics

        #expect(access.currentSessionId() == 1_700_000_000_000)
    }

    @Test("빈 사용자 속성은 보내지 않는다")
    func skipsEmptySetOnce() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)
        analytics.setDeviceId("device-1")

        analytics.setUserPropertiesOnce([:])

        #expect(!log.calls.contains { if case .amplitudeSetOnce = $0 { true } else { false } })
    }
}

@Suite("크래시 리포트")
struct CrashReportingTests {
    @Test("화면이 바뀔 때 화면 이름을, P0 이벤트는 이름만 남기고 프로퍼티 값은 남기지 않는다")
    func breadcrumbs() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.track(AnalyticsEvent("client_storyDetail_viewed", ["story_id": "story-1"]))
        analytics.track(AnalyticsEvent("client_storyDetail_thumbnail_clicked", ["story_id": "story-1"]))
        analytics.track(AnalyticsEvent("client_storyDetail_chatStartButton_clicked", ["story_id": "story-1"]))
        analytics.track(AnalyticsEvent("client_chat_messageInput_submitted", ["chat_id": "chat-1", "length": 12]))

        #expect(
            log.crashlyticsLogs == [
                "screen storyDetail",
                "event client_storyDetail_viewed",
                "event client_storyDetail_chatStartButton_clicked",
                "screen chat",
                "event client_chat_messageInput_submitted",
            ]
        )
        #expect(!log.crashlyticsLogs.contains { $0.contains("story-1") || $0.contains("chat-1") })
        #expect(log.calls.last(where: \.isScreenKey) == .crashlyticsSetValue("chat", key: "screen_name"))
    }

    @Test("행동 기록은 기기 ID 주입을 기다리지 않는다")
    func breadcrumbsBeforeDeviceId() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.track(AnalyticsEvent("client_storyOnboarding_viewed"))

        #expect(log.crashlyticsLogs == ["screen storyOnboarding", "event client_storyOnboarding_viewed"])
    }

    @Test("지속 키는 feature, story_id, chat_id만 쓰고 nil은 빈 값으로 지운다")
    func crashKeys() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.setCrashKeys(CrashKeys(feature: "chat", chatId: "chat-1"))

        #expect(
            log.calls == [
                .crashlyticsSetValue("chat", key: "feature"),
                .crashlyticsSetValue("", key: "story_id"),
                .crashlyticsSetValue("chat-1", key: "chat_id"),
            ]
        )
    }

    @Test(
        "예상하지 못한 네트워크, 응답 해석과 5xx만 non-fatal로 남기고 request ID는 그 보고에만 싣는다",
        arguments: [
            (DomainError.network, NonFatalReport?(NonFatalReport(errorType: "Network", status: nil, requestId: nil))),
            (.serialization, NonFatalReport(errorType: "Serialization", status: nil, requestId: nil)),
            (
                .server(status: 500, code: "INTERNAL", requestId: "req-1"),
                NonFatalReport(errorType: "Server", status: 500, requestId: "req-1")
            ),
            (
                .server(status: 503, code: nil, requestId: nil),
                NonFatalReport(errorType: "Server", status: 503, requestId: nil)
            ),
            (.server(status: 404, code: "NOT_FOUND", requestId: "req-2"), nil),
            (.server(status: 499, code: nil, requestId: nil), nil),
            (.unauthorized, nil),
            (.accountSuspended, nil),
            (.providerCancelled, nil),
            (.providerFailed(provider: .google, diagnostic: "x"), nil),
            (.providerNotConfigured(provider: .kakao), nil),
            (.unknown, nil),
        ]
    )
    func nonFatalFilter(error: DomainError, expected: NonFatalReport?) {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log)

        analytics.recordNonFatal(error)

        #expect(log.calls == (expected.map { [.crashlyticsRecord($0)] } ?? []))
        #expect(!log.calls.contains { if case .crashlyticsSetValue(_, "request_id") = $0 { true } else { false } })
    }

    @Test("Firebase가 없으면 크래시 리포트 없이 분석 이벤트만 보낸다")
    func withoutFirebase() {
        let log = SDKCallLog()
        let analytics = Analytics.fake(log: log, hasFirebase: false)

        analytics.setDeviceId("device-1")
        analytics.identify(userId: "member-1")
        analytics.track(AnalyticsEvent("client_chat_viewed"))
        analytics.setCrashKeys(CrashKeys(feature: "chat"))
        analytics.recordNonFatal(.network)
        analytics.beginDeviceIdChange()

        #expect(log.calls.allSatisfy { $0.isAmplitude })
        #expect(log.trackedEvents.map(\.name) == ["client_chat_viewed"])
    }
}

@Suite("이벤트 값과 설정")
struct AnalyticsValueTests {
    @Test(
        "error_type은 DomainError 종류의 고정 문자열이다",
        arguments: [
            (DomainError.network, "Network"),
            (.serialization, "Serialization"),
            (.server(status: 500, code: "X", requestId: "r"), "Server"),
            (.unauthorized, "Unauthorized"),
            (.accountSuspended, "AccountSuspended"),
            (.providerCancelled, "ProviderCancelled"),
            (.providerFailed(provider: .kakao, diagnostic: nil), "ProviderFailed"),
            (.providerNotConfigured(provider: .google), "ProviderNotConfigured"),
            (.unknown, "Unknown"),
        ]
    )
    func errorType(error: DomainError, expected: String) {
        #expect(error.analyticsErrorType == expected)
    }

    @Test("screen_name은 이름의 두 번째 토큰이고 값이 nil인 프로퍼티는 뺀다")
    func eventShape() {
        let position: Int? = nil
        let event = AnalyticsEvent(
            "client_storyList_storyCard_clicked",
            ["story_id": "story-1", "position": position.map(AnalyticsValue.int)]
        )

        #expect(event.screenName == "storyList")
        #expect(event.properties == ["story_id": "story-1"])
        #expect(AnalyticsEvent("single").screenName == "single")
    }

    @Test("Amplitude 키는 Info.plist에서 읽고 없거나 공백이면 빈 값이다")
    func configuration() {
        #expect(
            AnalyticsConfiguration(infoDictionary: ["ManyakAmplitudeAPIKey": "key"], isDebugBuild: true)
                .amplitudeAPIKey == "key"
        )
        #expect(
            AnalyticsConfiguration(infoDictionary: ["ManyakAmplitudeAPIKey": "  "], isDebugBuild: false)
                .amplitudeAPIKey.isEmpty
        )
        #expect(AnalyticsConfiguration(infoDictionary: [:], isDebugBuild: false).amplitudeAPIKey.isEmpty)
    }

    @Test("Amplitude에 보내지 않는 기기 문맥은 IP와 국가, 지역, 도시, DMA뿐이고 플랫폼과 OS, 앱 버전은 남는다")
    func amplitudeUntrackedContext() {
        #expect(AnalyticsConfiguration.amplitudeUntrackedContext == [.ipAddress, .country, .region, .city, .dma])
    }
}

extension SDKCallLog.Call {
    fileprivate var isAmplitude: Bool {
        switch self {
        case .amplitudeCreated, .amplitudeSetDeviceId, .amplitudeSetUserId, .amplitudeTrack, .amplitudeSetOnce: true
        case .crashlyticsSetUserId, .crashlyticsSetValue, .crashlyticsLog, .crashlyticsRecord: false
        }
    }

    fileprivate var isScreenKey: Bool {
        if case .crashlyticsSetValue(_, "screen_name") = self { return true }
        return false
    }
}
