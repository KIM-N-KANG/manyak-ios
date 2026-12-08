import Foundation
import ManyakCommon

/// `GET credits/policies` 응답입니다. 호환 필드 `chatTurnCost`는 읽지 않습니다.
struct CreditPolicyDTO: Decodable, Sendable {
    let signupReward: Int
    let inviteReward: Int
    let inviteMonthlyCap: Int
    let attendanceReward: Int
    let storyCreationCost: Int
    let chatImageCost: Int

    var entity: CreditPolicy {
        CreditPolicy(
            signupReward: signupReward,
            inviteReward: inviteReward,
            inviteMonthlyCap: inviteMonthlyCap,
            attendanceReward: attendanceReward,
            storyCreationCost: storyCreationCost,
            chatImageCost: chatImageCost
        )
    }
}

/// `GET users/me/trials` 응답입니다. `limit`이 `null`이면 무제한입니다.
struct TrialsDTO: Decodable, Sendable {
    struct Usage: Decodable, Sendable {
        let used: Int
        let limit: Int?

        var entity: TrialUsage {
            TrialUsage(used: used, limit: limit)
        }
    }

    let chatTurn: Usage
    let chatImage: Usage
    let storyCreation: Usage
    let storylineGeneration: Usage

    var entity: Trials {
        Trials(
            chatTurn: chatTurn.entity,
            chatImage: chatImage.entity,
            storyCreation: storyCreation.entity,
            storylineGeneration: storylineGeneration.entity
        )
    }
}

/// `POST users/me/credits/attendance` 응답입니다. 오늘 이미 받았으면 `rewarded`가 `false`인 200입니다.
struct AttendanceDTO: Decodable, Sendable {
    let rewarded: Bool
    let amount: Int

    var entity: AttendanceResult {
        rewarded ? .rewarded(amount: amount) : .alreadyAttended
    }
}

/// `GET users/me/credits/transactions` 응답입니다.
struct CreditTransactionPageDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let type: String
        let reason: String
        let amount: Int
        let title: String?
        let expiresAt: Date?
        let createdAt: Date

        var entity: CreditTransaction {
            CreditTransaction(
                // 계약에 없는 분류가 오면 한 줄 때문에 목록 전체를 버리지 않고 금액 부호로 표시합니다.
                type: CreditTransactionType(rawValue: type) ?? (amount < 0 ? .spend : .earn),
                reason: CreditTransactionReason(serverValue: reason),
                amount: amount,
                title: title,
                createdAt: createdAt,
                expiresAt: expiresAt
            )
        }
    }

    let items: [Item]
    let nextCursor: String?

    var entity: CreditTransactionPage {
        CreditTransactionPage(items: items.map(\.entity), nextCursor: nextCursor.map(CreditHistoryCursor.init))
    }
}
