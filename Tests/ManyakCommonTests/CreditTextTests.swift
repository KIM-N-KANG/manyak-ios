import Foundation
import ManyakCommon
import Testing

@Suite("이프 내역 줄 문구")
struct CreditTextTests {
    private func row(
        _ type: CreditTransactionType,
        _ reason: CreditTransactionReason,
        amount: Int = 20,
        title: String? = nil,
        createdAt: String = "2026-10-16T01:20:11Z",
        expiresAt: String? = nil
    ) -> CreditTransaction {
        CreditTransaction(
            type: type,
            reason: reason,
            amount: amount,
            title: title,
            createdAt: date(createdAt),
            expiresAt: expiresAt.map(date)
        )
    }

    private func date(_ text: String) -> Date {
        (try? Date.ISO8601FormatStyle().parse(text)) ?? .distantPast
    }

    @Test(
        "날짜는 기기 설정과 관계없이 KST 날짜이고 자정 경계에서 다음 날로 넘어간다",
        arguments: [
            ("2026-10-15T14:59:59Z", "2026-10-15"),
            ("2026-10-15T15:00:00Z", "2026-10-16"),
            ("2026-12-31T15:00:00Z", "2027-01-01"),
        ]
    )
    func kstDate(utc: String, day: String) {
        #expect(row(.spend, .chatTurn, createdAt: utc).createdDateText == day)
    }

    @Test("만료 행은 회수 기록일과 실제 만료일을 따로 보인다")
    func expiryDiffersFromCreatedDate() {
        let expired = row(.expire, .expire, createdAt: "2026-11-15T16:00:00Z", expiresAt: "2026-11-14T15:30:00Z")

        #expect(expired.createdDateText == "2026-11-16")
        #expect(expired.expiryText == "2026-11-15 만료")
        #expect(row(.spend, .chatTurn).expiryText == nil)
    }

    @Test("날짜 줄은 만료일이 있으면 발생일 옆에 잇고 없으면 발생일만 둔다")
    func dateLine() {
        let earned = row(.earn, .attendanceReward, createdAt: "2026-09-01T15:10:00Z", expiresAt: "2026-10-01T15:10:00Z")

        #expect(earned.dateLine == "2026-09-02 · 2026-10-02 만료")
        #expect(row(.spend, .chatTurn).dateLine == "2026-10-16")
    }

    @Test("획득은 +, 소모와 소멸은 -를 붙이고 천 단위로 끊는다")
    func amountSign() {
        #expect(row(.earn, .attendanceReward, amount: 1250).amountText == "+1,250")
        #expect(row(.spend, .chatTurn, amount: -20).amountText == "-20")
        #expect(row(.expire, .purchaseReversal, amount: -5000).amountText == "-5,000")
    }

    @Test(
        "사유마다 공통 라벨을 붙이고 구매와 구매 환불도 그대로 표시한다",
        arguments: [
            (CreditTransactionReason.signupReward, "가입 보상"),
            (.attendanceReward, "출석 체크 보상"),
            (.inviteReward, "친구 초대 보상"),
            (.refund, "사용 취소"),
            (.storyCreation, "스토리 완성"),
            (.chatTurn, "채팅 전송"),
            (.chatImage, "채팅 실시간 이미지 생성"),
            (.expire, "기간 만료"),
            (.purchase, "이프 구매"),
            (.purchaseReversal, "구매 환불"),
        ]
    )
    func reasonLabels(reason: CreditTransactionReason, label: String) {
        #expect(row(.earn, reason).reasonLabel == label)
    }

    @Test("모르는 사유는 목록을 실패시키지 않고 일반 변동으로 표시한다", arguments: ["ADMIN_GRANT", "NEW_REASON", "unknown"])
    func unknownReason(value: String) {
        let reason = CreditTransactionReason(serverValue: value)
        #expect(reason == .unknown)
        #expect(row(.earn, reason).reasonLabel == "이프 변동")
    }

    @Test("제목 없는 소모와 사용 취소는 삭제된 스토리이고 보상, 소멸과 구매에는 제목 줄이 없다")
    func subtitle() {
        #expect(row(.spend, .chatTurn, title: "달빛 아래의 약속").subtitle == "달빛 아래의 약속")
        #expect(row(.spend, .storyCreation).subtitle == "삭제된 스토리")
        #expect(row(.earn, .refund).subtitle == "삭제된 스토리")
        #expect(row(.earn, .attendanceReward).subtitle == nil)
        #expect(row(.expire, .expire).subtitle == nil)
        #expect(row(.earn, .purchase).subtitle == nil)
        #expect(row(.expire, .purchaseReversal).subtitle == nil)
    }

    @Test("새로고침 실패 문구")
    func refreshFailed() {
        #expect(CreditText.refreshFailed == "새로고침하지 못했어요")
    }
}
