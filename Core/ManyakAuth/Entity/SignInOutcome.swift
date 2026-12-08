import ManyakCommon

/// 제공자 로그인이 서버 인증까지 끝난 결과입니다.
public enum SignInOutcome: Sendable, Equatable {
    /// 토큰을 저장하고 회원을 공개했습니다.
    case member
    /// 계정과 토큰 없이 필수 동의를 기다립니다. 로그인 화면은 이 값으로 동의 시트를 띄웁니다.
    case consentRequired(PendingSignup)
}

/// 필수 동의를 마쳐야 끝나는 가입입니다. 대기 코드는 `ManyakAuth` 안에만 두고 이 값에 싣지 않습니다.
public struct PendingSignup: Sendable, Equatable {
    /// 동의가 필요한 항목만 `ConsentItem` 선언 순서로 둡니다. 비어 있지 않습니다.
    public let required: [RequiredConsent]
    /// 계정이 이미 있는 회원의 재동의입니다. 동의 요구 버전이 오른 기존 회원도 로그인하면 가입 대기로 동의를 받습니다.
    public let isExistingMember: Bool

    /// 대기 코드가 없는 공개 항목이라 시트와 테스트가 만들어도 가입을 완료할 수 없습니다.
    public init(required: [RequiredConsent], isExistingMember: Bool = false) {
        self.required = required
        self.isExistingMember = isExistingMember
    }
}
