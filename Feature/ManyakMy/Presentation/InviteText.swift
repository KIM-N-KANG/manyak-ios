import Foundation
import ManyakCommon

/// 친구 초대 공유 문구입니다. 문장은 Android 앱과 같습니다.
enum InviteText {
    /// 보상 수치를 모르면 자리 표시로 채웁니다. 웹 주소가 없으면 빈 줄로 둡니다.
    static func share(code: String, reward: Int?, url: URL?) -> InviteShareContent {
        let amount = reward.map(CreditText.amount) ?? MyText.amountPlaceholder
        return InviteShareContent(
            subject: MyText.inviteShareSubject(amount),
            message: MyText.inviteShareMessage(amount, code: code, url: url?.absoluteString ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
