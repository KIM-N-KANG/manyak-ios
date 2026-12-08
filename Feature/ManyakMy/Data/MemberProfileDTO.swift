import Foundation
import ManyakCommon

/// `GET auth/me`와 `PATCH users/me`의 응답입니다. 회원 suite 캐시에도 같은 형식으로 둡니다.
///
/// 계정 상태(`status`)는 읽지 않습니다. 정지는 재발급의 403만으로 판정합니다.
struct MemberProfileDTO: Codable, Equatable, Sendable {
    let id: String
    let nickname: String
    let profileImageUrl: String?
    let profileThumbnailBase64: String?
    let linkedProviders: [String]
    let creditBalance: Int
    let attendedToday: Bool

    var entity: MemberProfile {
        MemberProfile(
            id: id,
            nickname: nickname,
            profileImageURL: profileImageUrl.flatMap(URL.init(string:)),
            profileThumbnail: profileThumbnailBase64.flatMap { Data(base64Encoded: $0) },
            linkedProviders: AuthProvider.allCases.filter { provider in
                linkedProviders.contains { $0.lowercased() == provider.rawValue }
            },
            creditBalance: creditBalance,
            attendedToday: attendedToday
        )
    }
}
