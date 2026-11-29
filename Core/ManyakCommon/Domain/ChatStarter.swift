/// 새 채팅 하나를 만듭니다. 스토리 상세와 가입 온보딩이 함께 씁니다. 구현은 `ManyakChat`입니다.
public protocol ChatStarter: Sendable {
    /// - Parameters:
    ///   - startSettingId: 고른 시작 상황입니다. 없으면 서버가 첫 시작 상황으로 엽니다.
    ///   - personaId: 고른 페르소나입니다. 없으면 스토리 기본 주인공으로 시작합니다.
    /// - Returns: 만든 채팅의 ID입니다.
    func startChat(
        storyId: String,
        startSettingId: String?,
        personaId: String?
    ) async throws(CancellationError) -> DomainResult<String>
}
