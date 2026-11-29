import ManyakAnalytics
import Testing

@testable import ManyakNotification

struct PushPayloadTests {
    private let deepLink =
        "https://manyak.app/notices/n1?utm_source=push&utm_medium=push&utm_campaign=c%201&utm_content=notice"

    @Test("앞에서는 확인된 현재 회원의 알림만 표시한다")
    func showsOnlyCurrentMember() {
        let payload = PushPayload(userInfo: ["type": "NOTICE", "recipientId": "m1"])

        #expect(payload.showsInForeground(currentMemberId: "m1") { _, _ in false })
        #expect(!payload.showsInForeground(currentMemberId: "m2") { _, _ in false })
        #expect(!payload.showsInForeground(currentMemberId: nil) { _, _ in false })
        #expect(!PushPayload(userInfo: ["type": "NOTICE"]).showsInForeground(currentMemberId: "m1") { _, _ in false })
    }

    @Test("억제 대상 검수 결과는 표시하지 않는다")
    func suppressesWatchedModerationResult() {
        let payload = PushPayload(userInfo: [
            "type": "STORY_MODERATION_COMPLETED", "recipientId": "m1", "submissionId": "s1", "status": "APPROVED",
        ])

        #expect(!payload.showsInForeground(currentMemberId: "m1") { $0 == "s1" && $1 == "APPROVED" })
        #expect(payload.showsInForeground(currentMemberId: "m1") { _, _ in false })
    }

    @Test("알림 열기 이벤트는 UTM 네 값을 디코딩해 종류와 함께 싣는다")
    func openedEventCarriesUTM() {
        let event = PushPayload(userInfo: ["type": "NOTICE", "deepLink": deepLink]).openedEvent

        #expect(event?.name == "client_notification_opened")
        #expect(event?.properties["utm_campaign"] == .string("c 1"))
        #expect(event?.properties["utm_source"] == .string("push"))
        #expect(event?.properties["notification_type"] == .string("NOTICE"))
    }

    @Test("링크나 UTM이 없으면 알림 열기 이벤트를 보내지 않는다")
    func noEventWithoutUTM() {
        #expect(PushPayload(userInfo: ["type": "NOTICE"]).openedEvent == nil)
        #expect(PushPayload(userInfo: ["type": "NOTICE", "deepLink": "https://manyak.app/studio"]).openedEvent == nil)
        #expect(PushPayload(userInfo: ["deepLink": deepLink]).openedEvent == nil)
    }
}
