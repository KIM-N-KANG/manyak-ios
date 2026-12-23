import Foundation
import Testing

@testable import ManyakNavigation

@Suite("푸시와 알림함 웹 주소 해석")
struct EntryLinkTests {
    @Test(
        "진입 목적지 표의 경로를 목적지로 바꾼다",
        arguments: [
            ("https://manyak.app/stories/story-1", EntryDestination.stack([.storyDetail(storyId: "story-1")])),
            ("https://manyak.app/notices", .stack([.noticeList])),
            ("https://manyak.app/notices/notice-1", .stack([.noticeList, .noticeDetail(noticeId: "notice-1")])),
            ("https://manyak.app/studio", .tab(.studio)),
            ("https://manyak.app/my/credits", .stack([.creditCharge(initialTab: .purchase)])),
        ]
    )
    func mapsKnownPaths(link: String, expected: EntryDestination) {
        #expect(EntryLink.destination(forWebLink: link) == expected)
    }

    @Test(
        "이프 충전은 tab 값이 정확히 free와 history일 때만 그 탭으로 열고 나머지는 구매 탭이다",
        arguments: [
            ("?tab=history", CreditChargeTab.history),
            ("?tab=history&utm_source=push&utm_medium=x", .history),
            ("?utm_source=push&tab=history", .history),
            ("?tab=history&tab=free", .history),
            ("?tab=free&tab=history", .freeCharge),
            ("?tab=free", .freeCharge),
            ("?tab=purchase", .purchase),
            ("?tab=History", .purchase),
            ("?tab=HISTORY", .purchase),
            ("?tab=Free", .purchase),
            ("?tab=", .purchase),
            ("?tab", .purchase),
            ("?tabs=history", .purchase),
            ("", .purchase),
        ]
    )
    func creditChargeTab(query: String, expected: CreditChargeTab) {
        let destination = EntryLink.destination(forWebLink: "https://manyak.app/my/credits\(query)")

        #expect(destination == .stack([.creditCharge(initialTab: expected)]))
    }

    @Test(
        "UTM 쿼리, 조각, 끝 빗금과 www 호스트, 기본 포트, 대문자 스킴과 호스트는 같은 목적지다",
        arguments: [
            "https://manyak.app/stories/story-1?utm_source=push&utm_medium=story&utm_campaign=a&utm_content=b",
            "https://manyak.app/stories/story-1#section",
            "https://manyak.app/stories/story-1/",
            "https://www.manyak.app/stories/story-1",
            "https://manyak.app:443/stories/story-1",
            "HTTPS://MANYAK.APP/stories/story-1",
        ]
    )
    func acceptsEquivalentForms(link: String) {
        #expect(EntryLink.destination(forWebLink: link) == .stack([.storyDetail(storyId: "story-1")]))
    }

    @Test("경로의 퍼센트 인코딩은 풀어서 식별자로 쓴다")
    func decodesPercentEncodedSegment() {
        #expect(
            EntryLink.destination(forWebLink: "https://manyak.app/stories/story%2D1")
                == .stack([.storyDetail(storyId: "story-1")])
        )
    }

    @Test(
        "요청 경로를 바꿀 수 있는 식별자는 해석하지 않는다",
        arguments: [
            "https://manyak.app/stories/a%2Fb",
            "https://manyak.app/stories/..%2F..%2Fmembers%2Fme",
            "https://manyak.app/stories/..",
            "https://manyak.app/stories/.",
            "https://manyak.app/stories/%2E%2E",
            "https://manyak.app/stories/a%5Cb",
            "https://manyak.app/stories/a%20b",
            "https://manyak.app/stories/a%0Ab",
            "https://manyak.app/notices/..%2Fadmin",
            "https://manyak.app//stories/story-1",
            "https://manyak.app/stories//story-1",
            "https://manyak.app/stories/story-1//",
        ]
    )
    func rejectsPathChangingIdentifiers(link: String) {
        #expect(EntryLink.destination(forWebLink: link) == nil)
    }

    @Test(
        "허용 주소가 아니거나 모르는 경로는 해석하지 않는다",
        arguments: [
            "http://manyak.app/stories/story-1",
            "manyak://manyak.app/stories/story-1",
            "https://dev.manyak.app/stories/story-1",
            "https://manyak.app.evil.com/stories/story-1",
            "https://evil.com/stories/story-1",
            "https://manyak.app:8443/stories/story-1",
            "https://user@manyak.app/stories/story-1",
            "https://user:pass@manyak.app/stories/story-1",
            "https://manyak.app",
            "https://manyak.app/",
            "https://manyak.app/stories",
            "https://manyak.app/stories/story-1/chat",
            "https://manyak.app/Stories/story-1",
            "https://manyak.app/notices/notice-1/extra",
            "https://manyak.app/studio/drafts",
            "https://manyak.app/my",
            "https://manyak.app/my/credits/history",
            "https://manyak.app/chats/chat-1",
            "https://manyak.app/stories/%FF",
            "/stories/story-1",
            "not a url",
            "",
        ]
    )
    func rejectsOtherLinks(link: String) {
        #expect(EntryLink.destination(forWebLink: link) == nil)
    }
}

@Suite("외부 진입")
struct ExternalEntryTests {
    @Test(
        "앱 열기 링크는 스토리와 공지만 열고 제작, 이프 충전과 모르는 경로는 홈이다",
        arguments: [
            ("manyak://manyak.app/stories/story-1", EntryDestination.stack([.storyDetail(storyId: "story-1")])),
            ("manyak://manyak.app/notices", .stack([.noticeList])),
            ("manyak://manyak.app/notices/notice-1", .stack([.noticeList, .noticeDetail(noticeId: "notice-1")])),
            ("manyak://manyak.app/studio", .home),
            ("manyak://manyak.app/my/credits", .home),
            ("manyak://manyak.app/my/credits?tab=history", .home),
            ("manyak://manyak.app/chats/chat-1", .home),
            ("manyak://manyak.app", .home),
            ("manyak://manyak.app/", .home),
        ]
    )
    func appLinkDestinations(link: String, expected: EntryDestination) throws {
        let url = try #require(URL(string: link))
        let entry = try #require(ExternalEntry(appLink: url))

        #expect(entry == .appLink(expected))
    }

    @Test(
        "앱 열기 링크는 경로만 옮기고 쿼리, 조각, 포트와 사용자 정보는 쓰지 않는다",
        arguments: [
            "manyak://manyak.app/stories/story-1?utm_source=web",
            "manyak://manyak.app/stories/story-1#top",
            "manyak://manyak.app:1234/stories/story-1",
            "manyak://user@manyak.app/stories/story-1",
            "MANYAK://MANYAK.APP/stories/story-1",
        ]
    )
    func appLinkUsesPathOnly(link: String) throws {
        let entry = ExternalEntry(appLink: try #require(URL(string: link)))

        #expect(entry == .appLink(.stack([.storyDetail(storyId: "story-1")])))
    }

    @Test(
        "다른 스킴과 호스트의 링크는 진입이 아니다",
        arguments: [
            "https://manyak.app/stories/story-1",
            "manyak://www.manyak.app/stories/story-1",
            "manyak://dev.manyak.app/stories/story-1",
            "manyak://manyak.app.evil.com/stories/story-1",
            "manyak:///stories/story-1",
            "kakao1234://oauth?code=abc",
            "com.googleusercontent.apps.123:/oauth2redirect",
        ]
    )
    func ignoresOtherURLs(link: String) throws {
        #expect(ExternalEntry(appLink: try #require(URL(string: link))) == nil)
    }

    @Test("앱 열기 링크는 수신자를 비교하지 않는다")
    func appLinkIgnoresMember() throws {
        let url = try #require(URL(string: "manyak://manyak.app/notices"))
        let entry = try #require(ExternalEntry(appLink: url))

        #expect(entry.destination(currentMemberId: "member-1") == .stack([.noticeList]))
    }

    @Test(
        "푸시는 모든 허용 경로를 열고 없거나 해석하지 못한 링크는 홈이다",
        arguments: [
            ("https://manyak.app/stories/story-1", EntryDestination.stack([.storyDetail(storyId: "story-1")])),
            ("https://manyak.app/studio?utm_source=push", .tab(.studio)),
            ("https://manyak.app/my/credits?tab=history", .stack([.creditCharge(initialTab: .history)])),
            ("https://manyak.app/my/credits?tab=free", .stack([.creditCharge(initialTab: .freeCharge)])),
            ("https://manyak.app/notices/notice-1", .stack([.noticeList, .noticeDetail(noticeId: "notice-1")])),
            ("https://manyak.app/unknown", .home),
            ("https://evil.com/stories/story-1", .home),
            ("https://user@manyak.app/stories/story-1", .home),
            ("", .home),
        ]
    )
    func pushDestinations(link: String, expected: EntryDestination) {
        let entry = ExternalEntry(pushDeepLink: link, recipientId: "member-1")

        #expect(entry.destination(currentMemberId: "member-1") == expected)
    }

    @Test("링크가 없는 푸시는 홈이다")
    func pushWithoutLink() {
        let entry = ExternalEntry(pushDeepLink: nil, recipientId: "member-1")

        #expect(entry.destination(currentMemberId: "member-1") == .home)
    }

    @Test("수신자가 다르거나 없는 푸시는 홈이다", arguments: ["member-2", nil] as [String?])
    func pushForOtherMember(recipientId: String?) {
        let entry = ExternalEntry(pushDeepLink: "https://manyak.app/stories/story-1", recipientId: recipientId)

        #expect(entry.destination(currentMemberId: "member-1") == .home)
    }

    @Test("게스트에게 푸시는 수신자가 있든 없든 홈이고 앱 열기 링크는 그 목적지다", arguments: ["member-1", nil] as [String?])
    func guestEntries(recipientId: String?) throws {
        let push = ExternalEntry(pushDeepLink: "https://manyak.app/stories/story-1", recipientId: recipientId)
        #expect(push.destination(currentMemberId: nil) == .home)

        let url = try #require(URL(string: "manyak://manyak.app/stories/story-1"))
        let link = try #require(ExternalEntry(appLink: url))
        #expect(link.destination(currentMemberId: nil) == .stack([.storyDetail(storyId: "story-1")]))
    }
}

@Suite("회원만 여는 화면")
struct MemberRouteTests {
    @Test(
        "게스트는 스토리, 공지, 문서와 피드백만 연다",
        arguments: [
            .storyDetail(storyId: "s"), .storySearch, .noticeList, .noticeDetail(noticeId: "n"), .legal(.terms),
            .legal(.privacy), .feedback, .openSourceLicenses,
        ] as [Route]
    )
    func openToGuests(route: Route) {
        #expect(!route.requiresMember)
    }

    @Test(
        "제작, 채팅방, 계정과 알림 화면은 회원만 연다",
        arguments: [
            .storyEdit(storyId: "s"), .createMethod, .createKeyword(draftId: "d", resume: nil),
            .createStoryline(draftId: "d", resume: nil), .createAdditionalInfo(draftId: "d", storylineIndex: 0),
            .generalCreate(draftId: "d", resume: false), .generalResubmission(submissionId: "g"),
            .chatRoom(chatId: "c"), .creditCharge(initialTab: .purchase), .profileEdit, .personaList,
            .personaCreate(originStoryId: "s"), .personaEdit(personaId: "p"), .invite, .blockedAuthors, .withdrawal,
            .notificationInbox, .notificationSettings,
        ] as [Route]
    )
    func membersOnly(route: Route) {
        #expect(route.requiresMember)
    }
}

@Suite("하단 탭 표시")
struct TabBarTests {
    @Test("탭 루트에서만 보이고 화면이 하나라도 쌓이면 숨긴다")
    func visibleOnlyAtRoot() {
        #expect(MainTab.showsTabBar(over: []))
        #expect(!MainTab.showsTabBar(over: [.noticeList]))
        #expect(!MainTab.showsTabBar(over: [.storyDetail(storyId: "story-1"), .chatRoom(chatId: "chat-1")]))
    }

    @Test("탭 순서는 홈, 채팅, 제작, 탐색, 마이다")
    func tabOrder() {
        #expect(MainTab.allCases == [.home, .chat, .studio, .explore, .my])
    }
}
