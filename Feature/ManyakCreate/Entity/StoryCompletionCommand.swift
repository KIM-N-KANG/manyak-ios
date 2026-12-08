import Foundation

/// 간편 제작 스토리 완성 요청입니다. 완성 POST 본문, 기기 기록 `completionCommand` 열과 서버 초안 payload의
/// `completionRequest`가 같은 키를 씁니다.
///
/// 같은 입력으로 다시 완성하면 같은 `requestId`를 써서 서버가 같은 요청으로 봅니다. 응답을 잃은 요청을 다시 보내도
/// 이프를 두 번 쓰지 않습니다.
public struct StoryCompletionCommand: Equatable, Codable, Sendable {
    public static let publicVisibility = "PUBLIC"
    public static let privateVisibility = "PRIVATE"

    public let requestId: String
    public let simpleCreationId: Int64
    public let storylineId: Int64
    /// 고른 추천을 고른 순서대로, 그 뒤에 비어 있지 않은 자유 입력을 입력 순서대로 둡니다.
    public let additionalInfos: [String]
    /// 화풍 code입니다.
    public let artStyle: String?
    /// `PUBLIC` 또는 `PRIVATE`입니다.
    public let visibility: String
    /// 서버가 접수하며 지울 초안 ID입니다. 완성이 확정 실패하면 이 ID의 추가 정보 초안으로 되돌립니다.
    public let draftId: String?

    public init(
        requestId: String,
        simpleCreationId: Int64,
        storylineId: Int64,
        additionalInfos: [String],
        artStyle: String?,
        visibility: String,
        draftId: String?
    ) {
        self.requestId = requestId
        self.simpleCreationId = simpleCreationId
        self.storylineId = storylineId
        self.additionalInfos = additionalInfos
        self.artStyle = artStyle
        self.visibility = visibility
        self.draftId = draftId
    }

    /// 앞 요청과 입력이 모두 같으면 그 `requestId`를, 하나라도 다르면 새 `requestId`를 씁니다.
    /// 화풍이나 공개 범위만 바꿔도 앞 요청의 결과가 돌아오지 않도록 새 요청입니다.
    init(
        reusing previous: StoryCompletionCommand?,
        simpleCreationId: Int64,
        storylineId: Int64,
        additionalInfos: [String],
        artStyle: String?,
        visibility: String,
        draftId: String,
        newRequestId: () -> String = { UUID().uuidString.lowercased() }
    ) {
        let sameInput =
            previous.map {
                $0.simpleCreationId == simpleCreationId && $0.storylineId == storylineId
                    && $0.additionalInfos == additionalInfos && $0.artStyle == artStyle
                    && $0.visibility == visibility
            } ?? false
        self.init(
            requestId: sameInput ? previous?.requestId ?? newRequestId() : newRequestId(),
            simpleCreationId: simpleCreationId,
            storylineId: storylineId,
            additionalInfos: additionalInfos,
            artStyle: artStyle,
            visibility: visibility,
            draftId: draftId
        )
    }

    private enum CodingKeys: String, CodingKey {
        case requestId, simpleCreationId, storylineId, additionalInfos, artStyle, visibility, draftId
    }

    /// 공개 범위가 없던 요청은 비공개로 읽습니다(Android가 비공개일 때 키를 뺐습니다).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        requestId = try container.decode(String.self, forKey: .requestId)
        simpleCreationId = try container.decode(Int64.self, forKey: .simpleCreationId)
        storylineId = try container.decode(Int64.self, forKey: .storylineId)
        additionalInfos = (try? container.decodeIfPresent([String].self, forKey: .additionalInfos)) ?? []
        artStyle = try? container.decodeIfPresent(String.self, forKey: .artStyle)
        visibility = (try? container.decodeIfPresent(String.self, forKey: .visibility)) ?? Self.privateVisibility
        draftId = try? container.decodeIfPresent(String.self, forKey: .draftId)
    }

    /// 없는 값도 `null`로 써서 다른 플랫폼이 같은 모양으로 읽게 합니다.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(requestId, forKey: .requestId)
        try container.encode(simpleCreationId, forKey: .simpleCreationId)
        try container.encode(storylineId, forKey: .storylineId)
        try container.encode(additionalInfos, forKey: .additionalInfos)
        try container.encode(artStyle, forKey: .artStyle)
        try container.encode(visibility, forKey: .visibility)
        try container.encode(draftId, forKey: .draftId)
    }
}

/// 완성 요청 POST와 복구 조회가 돌려준 완성 스토리입니다.
public struct CompletedStory: Equatable, Sendable {
    public let id: String
    public let title: String
}
