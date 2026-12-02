import ManyakCommon

/// 채팅 상세 조회입니다. 진입, 확정과 실패 판정이 모두 이 결과를 기준으로 씁니다.
public protocol ChatDetailSource: Sendable {
    func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail>
}

/// 마지막 턴의 추천 입력 생성입니다. 성공은 저장 신호이고 화면은 상세를 다시 읽어 저장된 추천을 씁니다. 이프를 쓰지 않습니다.
public protocol ChatChoicesGenerating: Sendable {
    func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void>
}

/// 채팅 모델 목록입니다. 헤더가 지금 모델의 이름을 보이는 데 씁니다.
public protocol ChatModelSource: Sendable {
    func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]>
}
