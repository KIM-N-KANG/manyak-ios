import Foundation

/// 프로필 이미지 프리셋 하나입니다. 저장할 때는 키를 보내고 표시와 선택 판정은 이미지 주소로 합니다.
public struct ProfilePreset: Equatable, Sendable, Identifiable {
    public let key: String
    public let imageURL: URL?
    public let thumbnail: Data?

    public var id: String {
        key
    }

    public init(key: String, imageURL: URL?, thumbnail: Data?) {
        self.key = key
        self.imageURL = imageURL
        self.thumbnail = thumbnail
    }
}
