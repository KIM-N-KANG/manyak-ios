/// 회원이 만든 페르소나입니다. `description`은 페르소나를 고른 채팅에서 스토리의 주인공 설정을 통째로 대신하는 글입니다.
public struct Persona: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let description: String

    public init(id: String, name: String, description: String) {
        self.id = id
        self.name = name
        self.description = description
    }

    /// 서버가 받는 회원당 페르소나 수의 상한입니다. 넘으면 409로 거절합니다.
    public static let maxCount = 10
}

/// 스토리 상세에서 만든 새 페르소나입니다. 그 상세로 돌아왔을 때 미리 선택합니다.
public struct CreatedPersona: Equatable, Sendable {
    public let storyId: String
    public let personaId: String

    public init(storyId: String, personaId: String) {
        self.storyId = storyId
        self.personaId = personaId
    }
}
