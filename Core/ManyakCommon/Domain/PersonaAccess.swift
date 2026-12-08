import Observation

/// 스토리 상세가 페르소나를 고르는 데 필요한 것만 엽니다. 생성, 수정, 삭제는 `ManyakMy`의 저장소가 맡습니다.
///
/// 목록은 회원 귀속 값이라 앱 수명 동안 한 곳에 두고 로그아웃 정리에서 비웁니다. 구현은 `ManyakMy`입니다.
@MainActor
public protocol PersonaAccess: AnyObject, Observable, Sendable {
    /// 마지막으로 받은 내 페르소나(응답 순서)입니다. 아직 받지 못했으면 `nil`입니다.
    var personas: [Persona]? { get }
    /// 스토리 상세에서 만든 새 페르소나입니다. 메모리에만 두어 앱을 새로 띄우면 남지 않습니다.
    /// 목록 다시 읽기가 실패해도 남습니다.
    var createdPersona: CreatedPersona? { get }
    /// 목록을 다시 읽습니다. 실패해도 들고 있던 목록을 지우지 않습니다.
    func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]>
    /// 사용자가 직접 다른 주인공을 고르거나 채팅을 시작하면 생성 항목의 미리 선택을 소비합니다.
    func consumeCreatedPersona()
}
