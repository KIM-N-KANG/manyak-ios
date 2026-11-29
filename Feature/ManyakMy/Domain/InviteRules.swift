import ManyakCommon

/// 초대 코드 입력 규칙입니다. 영문과 숫자만 남기고 대문자로 바꿔 8자에서 멈춥니다.
enum InviteCode {
    static let length = 8

    static func sanitized(_ input: String) -> String {
        String(input.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased().prefix(length))
    }
}

/// 초대 화면이 보내는 요청입니다. 앱은 `InviteAPI`를 넘기고 테스트는 대역을 넘깁니다.
protocol InviteRequests: Sendable {
    func invite() async throws(CancellationError) -> DomainResult<InviteInfo>
    func redeem(_ code: String) async throws(CancellationError) -> DomainResult<InviteRedemption>
}
