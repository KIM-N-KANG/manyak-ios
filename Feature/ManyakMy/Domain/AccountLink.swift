import ManyakCommon

/// 계정 연동 실패의 사유입니다. 어느 실패도 세션을 끝내지 않습니다.
public enum AccountLinkFailure: Equatable, Sendable {
    /// 사용자가 제공자 화면을 닫았습니다. 안내하지 않습니다.
    case cancelled
    /// 이 계정에 이미 연동된 제공자입니다. 회원 정보를 다시 읽어 칩을 맞춥니다.
    case alreadyLinked
    /// 방금 인증한 소셜 계정이 다른 회원에 연동돼 있습니다. 로그아웃 뒤 그 계정으로 로그인하도록 안내합니다.
    case linkedToOtherUser
    /// 재인증이나 대상 인증의 신원 확인 실패와 그 밖의 실패입니다.
    case failed(DomainError)
}

extension AccountLinkFailure {
    init(_ error: DomainError) {
        switch error {
        case .providerCancelled: self = .cancelled
        case .server(409, "PROVIDER_ALREADY_LINKED", _): self = .alreadyLinked
        case .server(409, "SOCIAL_ACCOUNT_LINKED_TO_OTHER_USER", _): self = .linkedToOtherUser
        default: self = .failed(error)
        }
    }
}

/// 마이가 계정을 연동하는 통로입니다. 앱은 `AccountLinker`를 넘기고 테스트는 대역을 넘깁니다.
protocol AccountLinking: Sendable {
    func link(current: AuthProvider, target: AuthProvider) async throws(CancellationError) -> DomainResult<Void>
}
