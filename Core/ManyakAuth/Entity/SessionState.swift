/// 화면과 루트가 관찰하는 세션 상태입니다. 로그인한 회원만 앱을 쓰므로 `guest`는 로그인 화면을 뜻합니다.
public enum SessionState: Sendable, Equatable {
    /// 시작 판정 전이거나 종료 정리가 진행 중입니다. 로그인 화면도 회원 화면도 만들지 않습니다.
    case pending
    /// 읽을 수 있는 토큰 쌍이 없습니다. `notice`는 직전 세션이 끝난 이유이며 안내가 필요 없으면 없습니다.
    case guest(notice: SessionEndNotice?)
    /// 읽을 수 있는 토큰 쌍이 있습니다. 서버 세션 조회 성공을 조건으로 삼지 않습니다.
    case member
    /// 종료 정리가 재시도를 다 쓰고도 끝나지 않았습니다. 이전 회원 데이터가 남아 있어 새 로그인을 막습니다.
    case cleanupFailed
}

/// 세션이나 동의를 기다리던 가입이 사용자 의사와 관계없이 끝난 이유입니다. 로그인 화면이 안내 문구를 고르는 데 씁니다.
public enum SessionEndNotice: Sendable, Equatable, CaseIterable {
    /// 재발급이 401로 거절됐거나 저장된 토큰이 손상됐습니다.
    case reauthenticationRequired
    /// 재발급이 403으로 거절됐습니다. 정지 사유는 보이지 않습니다.
    case accountSuspended
    /// 서버 회전은 끝났지만 새 토큰을 저장하지 못했습니다. 이전 refresh 토큰은 이미 쓸 수 없습니다.
    case tokenPersistenceFailed
    /// 가입 대기 코드가 만료됐거나 이미 쓰였습니다. 소셜 인증부터 다시 해야 합니다.
    case signupExpired
    /// 가입을 기다리는 사이 약관 버전이나 필요한 항목이 바뀌었습니다. 소셜 인증부터 다시 해 현행 버전을 받습니다.
    case signupOutdated
}
