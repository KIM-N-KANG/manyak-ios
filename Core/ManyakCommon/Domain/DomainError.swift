/// 계층을 지나는 실패의 종류입니다. 문구는 모르고 `userMessage`가 붙입니다.
public enum DomainError: Error, Equatable, Sendable {
    /// 연결 실패와 시간 초과. 세션을 끝내지 않습니다.
    case network
    /// 응답 해석 실패. 계약 불일치라 재시도로 낫지 않습니다.
    case serialization
    /// 서버 오류 응답. `requestId`는 서버 로그 상관용이며 사용자에게 보이지 않습니다.
    case server(status: Int, code: String?, requestId: String?)
    case unauthorized
    case accountSuspended
    /// 사용자가 제공자 화면을 닫았습니다. 실패 안내와 폴백이 없습니다.
    case providerCancelled
    case providerFailed(provider: AuthProvider, diagnostic: String?)
    /// 빌드에 제공자 키가 없습니다. 빈 키로 SDK를 부르지 않도록 호출 전에 거릅니다.
    case providerNotConfigured(provider: AuthProvider)
    case unknown

    /// AI가 입력 내용을 이유로 생성을 거절했습니다. 같은 입력은 다시 거절되므로 재시도 대신 입력을 고치게 합니다.
    public var isContentRejected: Bool {
        if case .server(_, "CONTENT_REJECTED", _) = self { return true }
        return false
    }

    /// 요청한 회원이 차단한 작성자의 스토리입니다. 없는 스토리와 달리 차단을 해제하면 다시 열 수 있습니다.
    public var isAuthorBlocked: Bool {
        if case .server(404, "AUTHOR_BLOCKED", _) = self { return true }
        return false
    }
}

/// 요청 함수는 취소만 `CancellationError`로 던지고 나머지 실패는 이 결과의 실패로 돌려줍니다.
public typealias DomainResult<Value> = Result<Value, DomainError>
