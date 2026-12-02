import Foundation

/// 간편 제작에서 고르는 화풍입니다. 서버가 준 순서대로 보입니다.
public struct ArtStyle: Equatable, Sendable, Identifiable {
    /// 완성 요청과 진행 기록에 쓰는 값입니다.
    public let code: String
    public let name: String
    /// 없으면 기본 심벌을 보입니다.
    public let previewImageURL: URL?

    public var id: String { code }

    public init(code: String, name: String, previewImageURL: URL?) {
        self.code = code
        self.name = name
        self.previewImageURL = previewImageURL
    }
}
