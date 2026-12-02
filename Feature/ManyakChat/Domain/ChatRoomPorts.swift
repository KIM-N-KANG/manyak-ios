import ManyakCommon

/// 채팅 상세 조회입니다. 진입, 확정과 실패 판정이 모두 이 결과를 기준으로 씁니다.
public protocol ChatDetailSource: Sendable {
    func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail>
}

/// 마지막 턴의 추천 입력 생성입니다. 성공은 저장 신호이고 화면은 상세를 다시 읽어 저장된 추천을 씁니다. 이프를 쓰지 않습니다.
public protocol ChatChoicesGenerating: Sendable {
    func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void>
}

/// 채팅 모델 목록과 채팅별 응답 설정(모델, 긴 응답)입니다. 응답 설정은 기기가 아니라 서버에 채팅마다 둡니다.
public protocol ChatModelSource: Sendable {
    func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]>
    /// 바꾼 필드 하나만 저장합니다. 진행 중인 턴은 시작 때 값으로 끝나고 다음 요청부터 적용됩니다.
    func changeSettings(
        chatId: String,
        _ change: ChatSettingsChange
    ) async throws(CancellationError)
        -> DomainResult<Void>
}

/// 채팅 응답 설정의 변경 하나입니다.
public enum ChatSettingsChange: Equatable, Sendable {
    case model(code: String)
    case longResponse(Bool)
}

/// 채팅 메뉴와 턴 조작 가운데 생성이 아닌 서버 요청입니다.
public protocol ChatMenuActions: Sendable {
    /// 이미 지워진 채팅(404)도 지우려던 결과와 같아 성공입니다.
    func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void>
    /// 공유본을 발급하고 그 ID를 돌려줍니다. 웹 주소는 화면 쪽이 붙입니다.
    func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String>
    /// 그 턴의 응답까지 복사한 새 채팅을 만들고 그 ID를 돌려줍니다. 원래 채팅은 바뀌지 않고 이프를 쓰지 않습니다.
    func forkChat(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<String>
}
