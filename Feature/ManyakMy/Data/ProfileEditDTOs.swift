import Foundation

/// `GET profile-presets` 응답의 항목입니다. 순서는 서버가 정합니다.
struct ProfilePresetDTO: Decodable, Sendable {
    let key: String
    let imageUrl: String
    let thumbnailBase64: String?

    var entity: ProfilePreset {
        ProfilePreset(
            key: key,
            imageURL: URL(string: imageUrl),
            thumbnail: thumbnailBase64.flatMap { Data(base64Encoded: $0) }
        )
    }
}

/// `PATCH users/me`의 본문입니다. 바뀐 필드만 싣고 바뀌지 않은 필드는 키를 빼서 보냅니다.
struct ProfileUpdateBody: Encodable, Sendable {
    let nickname: String?
    let profileImagePreset: String?
}
