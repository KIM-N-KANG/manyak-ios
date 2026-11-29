import Foundation
import ManyakCommon

/// 제공자에게서 서버로 보낼 ID 토큰을 받는 포트입니다. 앱 타깃이 제공자 SDK로 구현하고 테스트는 대역을 넣습니다.
///
/// 구현은 제공자가 준 이메일, 이름과 사진을 읽지 않고 ID 토큰만 꺼냅니다. SDK 콜백은 `ProviderSDKResult`로 바꿉니다.
public protocol ProviderIdentity: Sendable {
    func idToken(for provider: AuthProvider) async -> DomainResult<String>
}

/// 카카오 SDK 오류의 종류와 사유 이름입니다. 앱 타깃의 SDK 구현이 SDK 오류를 이 값으로 옮겨 넘깁니다.
///
/// SDK 메시지와 오류 정보에는 서버 응답 내용이 들어갈 수 있어 담지 않습니다.
public struct KakaoSDKError: Error, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case client, api, auth, apps
    }

    let kind: Kind
    /// SDK 사유 열거형의 case 이름입니다.
    let reason: String

    public init(kind: Kind, reason: String) {
        self.kind = kind
        self.reason = reason
    }

    /// 사용자가 카카오 로그인 화면을 닫은 실패입니다.
    public static let cancelled = KakaoSDKError(kind: .client, reason: "Cancelled")
}

/// 제공자 SDK 콜백을 SDK 타입 없이 로그인 결과로 바꿉니다.
public enum ProviderSDKResult {
    /// 카카오톡 로그인이 취소 외 이유로 실패하면 카카오 계정 로그인으로 넘깁니다.
    /// 취소를 넘기면 사용자가 로그인을 그만둘 방법이 없어 취소는 그대로 돌려줍니다.
    @MainActor
    public static func kakaoIdToken(
        talk: () async -> DomainResult<String>,
        account: () async -> DomainResult<String>
    ) async -> DomainResult<String> {
        switch await talk() {
        case .success(let idToken): .success(idToken)
        case .failure(.providerCancelled): .failure(.providerCancelled)
        case .failure: await account()
        }
    }

    /// `error`는 Google SDK가 준 오류 그대로입니다. 취소는 SDK의 `kGIDSignInErrorDomain`과 `kGIDSignInErrorCodeCanceled` 값으로 가립니다.
    public static func google(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        if let error = error as NSError? {
            if error.domain == googleErrorDomain, error.code == googleCanceledCode {
                return .failure(.providerCancelled)
            }
            return .failure(.providerFailed(provider: .google, diagnostic: "\(error.domain)#\(error.code)"))
        }
        guard let idToken else { return .failure(.providerFailed(provider: .google, diagnostic: "missing-id-token")) }
        return .success(idToken)
    }

    /// `error`는 카카오 SDK 오류를 옮긴 `KakaoSDKError`이거나 SDK 오류가 아닌 오류 그대로입니다.
    public static func kakao(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        if let error {
            if error as? KakaoSDKError == .cancelled {
                return .failure(.providerCancelled)
            }
            return .failure(.providerFailed(provider: .kakao, diagnostic: kakaoDiagnostic(error)))
        }
        // OIDC가 꺼진 카카오 앱은 토큰을 주지만 ID 토큰이 비어 서버 로그인을 할 수 없습니다.
        guard let idToken else { return .failure(.providerFailed(provider: .kakao, diagnostic: "missing-id-token")) }
        return .success(idToken)
    }

    private static let googleErrorDomain = "com.google.GIDSignIn"
    private static let googleCanceledCode = -5

    /// 실패 사유만 남깁니다.
    private static func kakaoDiagnostic(_ error: any Error) -> String {
        guard let error = error as? KakaoSDKError else { return String(describing: type(of: error)) }
        return "\(error.kind.rawValue)-\(error.reason)"
    }
}
