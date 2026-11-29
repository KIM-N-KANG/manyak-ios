import ManyakCommon

/// 인증 요청에 붙이는 access 토큰입니다. 값은 로그, 분석과 화면에 넘기지 않습니다.
public struct AccessToken: Sendable, Equatable {
    public let value: String
    /// 토큰을 받은 세션 세대입니다. 401 뒤 재발급이 다른 세션의 토큰으로 재전송하지 않게 합니다.
    public let generation: UInt64

    public init(value: String, generation: UInt64) {
        self.value = value
        self.generation = generation
    }
}

/// 인증 클라이언트가 토큰을 얻는 포트입니다. 구현은 `ManyakAuth`가 합니다.
///
/// 만료 전 선제 재발급, 앱 전체에서 하나만 실행하는 재발급과 세대 확인은 구현이 맡습니다.
/// 인증 클라이언트는 401을 받은 요청마다 `accessToken(afterUnauthorized:)`를 한 번만 부르고 한 번만 재전송합니다.
public protocol AccessTokenProvider: Sendable {
    /// 요청에 붙일 토큰입니다. 만료가 임박했으면 재발급을 거친 토큰을 돌려줍니다.
    /// 세션이 없거나 끝났으면 `unauthorized`, 재발급이 네트워크나 서버 오류로 실패했으면 그 실패입니다.
    /// 실패면 요청을 보내지 않고 그 실패를 돌려줍니다.
    func accessToken() async throws(CancellationError) -> DomainResult<AccessToken>

    /// `rejected`를 실은 요청이 401을 받았습니다. 같은 세대에서 이미 교체된 토큰이면 현재 토큰을, 현재 토큰이면 재발급한 토큰을 돌려줍니다.
    /// 세대가 바뀌었으면 `unauthorized`를 돌려줍니다. 인증 클라이언트도 세대가 다른 토큰으로는 재전송하지 않습니다.
    /// 성공이면 원 요청을 그 토큰으로 한 번 재전송하고, 실패면 원 요청이 그 실패로 끝납니다.
    func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken>
}
