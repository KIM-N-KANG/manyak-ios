import Foundation
import ManyakCommon

/// 생성 스트림을 여는 요청입니다.
public enum ChatStreamRequest: Equatable, Sendable {
    /// 이어쓰기입니다. `lastTurnId`는 화면이 본 마지막 턴이며 첫 턴은 `nil`을 명시해 보냅니다.
    case `continue`(userInput: String, source: ChatInputSource, lastTurnId: Int64?, realtimeImage: Bool)
    /// 마지막 턴의 재생성입니다. 사용자 입력은 다시 보내지 않습니다.
    case regenerate(turnId: Int64, realtimeImage: Bool)
    /// 입력 수정입니다. 그 턴부터 숨기고 고친 입력으로 새 턴을 만듭니다. 입력의 앞뒤 공백은 보낼 때 지웁니다.
    case edit(turnId: Int64, userInput: String, realtimeImage: Bool)
    /// 같은 생성을 처음부터 다시 받습니다. 새 생성과 과금을 시작하지 않습니다.
    case reconnect(generationId: String)
}

/// 보낸 입력이 어디서 왔는지입니다. 서버는 문장만으로 추천을 그대로 보냈는지 가릴 수 없어 클라이언트가 정합니다.
public enum ChatInputSource: Equatable, Sendable {
    /// 직접 쓴 입력입니다.
    case typed
    /// 추천을 그대로 보냈습니다. 순번은 1부터이며 원본 턴이 없으면(처음 추천) 순번도 싣지 않습니다.
    case choice(sourceTurnId: Int64?, order: Int)
    /// 추천을 채운 뒤 고쳐 보냈습니다.
    case editedChoice(sourceTurnId: Int64?, order: Int)
}

/// 생성 스트림에서 받은 진행 이벤트입니다. 끝은 `ChatStreamEnd`로 따로 돌려줍니다.
public enum ChatStreamEvent: Equatable, Sendable {
    /// 생성이 시작됐습니다. 생성 ID를 해석하지 못하면 없습니다. 이어받기에서도 처음부터 다시 오므로 진행 조각을 비웁니다.
    case started(generationId: String?)
    /// 본문 조각입니다. 받은 순서대로 이어 붙입니다.
    case token(String)
    /// 도착 위치의 인물 이미지입니다. 반복해 와도 반복해 보입니다.
    case characterImage(name: String, url: String)
}

/// 스트림 하나가 끝난 방식입니다. 취소는 여기에 넣지 않고 `CancellationError`로 던집니다.
public enum ChatStreamEnd: Equatable, Sendable {
    /// `completed`를 받았습니다. 확정 본문은 상세를 다시 읽어 씁니다.
    case completed
    /// `error`를 받았습니다. 코드와 메시지는 분기와 문구에 쓰지 않습니다.
    case failed
    /// 연 뒤 종료 이벤트 없이 끊겼습니다. EOF, 읽기 오류와 60초 무수신이 여기에 듭니다.
    case dropped
    /// 응답이 오지 않은 채 네트워크가 실패했습니다. 서버가 요청을 받았는지 알 수 없습니다.
    case unreachable
    /// 스트림을 열지 못했습니다. 상태가 있으면 함께 넘깁니다. 2xx인데 SSE가 아니면 상태 없이 `serialization`입니다.
    case rejected(status: Int?, error: DomainError)
}

/// 생성 스트림입니다. 요청 하나가 스트림 하나이며 같은 요청을 두 번 열면 서버에 두 번 갑니다.
public protocol ChatGenerationStreaming: Sendable {
    /// 스트림을 열고 끝날 때까지 이벤트를 차례로 넘깁니다. `onEvent`가 돌아와야 다음 바이트를 읽습니다.
    func stream(
        chatId: String,
        _ request: ChatStreamRequest,
        onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> ChatStreamEnd
}
