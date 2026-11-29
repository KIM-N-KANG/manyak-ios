import Foundation
import ManyakCommon

/// 회원 정보입니다. 출처는 세션 조회(`auth/me`)와 프로필 수정 응답이고 둘은 같은 형식입니다.
public struct MemberProfile: Equatable, Sendable {
    public let id: String
    public let nickname: String
    public let profileImageURL: URL?
    /// 48px 인라인 썸네일입니다. 원본을 받기 전에 먼저 깝니다.
    public let profileThumbnail: Data?
    /// 서버 순서(Google, Kakao)입니다. 앱이 모르는 제공자는 뺍니다.
    public let linkedProviders: [AuthProvider]
    public let creditBalance: Int
    /// KST 자정 기준입니다.
    public let attendedToday: Bool

    public init(
        id: String,
        nickname: String,
        profileImageURL: URL?,
        profileThumbnail: Data?,
        linkedProviders: [AuthProvider],
        creditBalance: Int,
        attendedToday: Bool
    ) {
        self.id = id
        self.nickname = nickname
        self.profileImageURL = profileImageURL
        self.profileThumbnail = profileThumbnail
        self.linkedProviders = linkedProviders
        self.creditBalance = creditBalance
        self.attendedToday = attendedToday
    }

    public var memberCredit: MemberCredit {
        MemberCredit(balance: creditBalance, attendedToday: attendedToday)
    }
}
