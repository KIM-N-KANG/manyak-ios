import CryptoKit
import Foundation
import ManyakCommon

/// 제공자에게서 서버로 보낼 신원 증명을 받는 포트입니다. 앱 타깃이 제공자 SDK로 구현하고 테스트는 대역을 넣습니다.
///
/// 구현은 제공자가 준 이메일, 이름과 사진을 읽지 않고 증명만 꺼냅니다. SDK 콜백은 `ProviderSDKResult`로 바꿉니다.
public protocol ProviderIdentity: Sendable {
    func credential(for provider: AuthProvider) async -> DomainResult<ProviderCredential>
}

/// 제공자가 발급한 신원 증명입니다. 서버 로그인, 연동 재인증과 연동 요청에 싣고 저장하지 않습니다.
///
/// Google과 Kakao는 ID 토큰뿐이고 Apple은 요청에 넣은 nonce의 원문, 인가 코드와 Apple 사용자 식별자가 함께 옵니다.
public struct ProviderCredential: Sendable, Equatable {
    /// Apple은 `identityToken`입니다.
    public let idToken: String
    /// Apple 요청에 해시를 넣은 nonce의 원문입니다. 서버가 해시해 증명과 대조합니다.
    public let nonce: String?
    /// Apple이 준 인가 코드입니다. 서버가 탈퇴 때 철회할 토큰을 받는 데 씁니다.
    public let authorizationCode: String?
    /// Apple이 이 앱에 준 사용자 식별자입니다. 서버로 보내지 않고 인증 철회 확인에만 씁니다.
    public let appleUserID: String?

    private init(idToken: String, nonce: String?, authorizationCode: String?, appleUserID: String?) {
        self.idToken = idToken
        self.nonce = nonce
        self.authorizationCode = authorizationCode
        self.appleUserID = appleUserID
    }

    /// Google과 Kakao의 ID 토큰입니다.
    public static func idToken(_ idToken: String) -> ProviderCredential {
        ProviderCredential(idToken: idToken, nonce: nil, authorizationCode: nil, appleUserID: nil)
    }

    /// Apple 로그인 결과입니다. `nonce`는 Apple 요청에 해시를 넣은 그 값입니다.
    public static func apple(
        identityToken: String,
        nonce: AppleNonce,
        authorizationCode: String?,
        userID: String
    ) -> ProviderCredential {
        ProviderCredential(
            idToken: identityToken,
            nonce: nonce.raw,
            authorizationCode: authorizationCode,
            appleUserID: userID
        )
    }
}

/// Apple 로그인 요청마다 새로 만드는 nonce입니다. Apple 요청에는 `hashed`, 서버에는 `raw`를 보냅니다.
///
/// 원문 없이 가로챈 identityToken을 다른 로그인 요청에 끼워 넣지 못하게 합니다.
public struct AppleNonce: Sendable, Equatable {
    public let raw: String

    public init(raw: String) {
        self.raw = raw
    }

    /// 32바이트 난수를 URL에 안전한 base64로 쓴 원문입니다. 시스템 난수 생성기는 Apple 플랫폼에서 암호학적으로 안전합니다.
    public static func random() -> AppleNonce {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        let raw = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return AppleNonce(raw: raw)
    }

    /// 원문을 UTF-8로 SHA-256 한 소문자 16진 문자열입니다. 서버가 같은 규칙으로 증명의 `nonce`와 대조합니다.
    public var hashed: String {
        SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }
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

/// 사용자가 Google 로그인 화면을 닫은 실패입니다. 앱 타깃의 SDK 구현이 SDK의 취소 오류를 이 값으로 옮겨 넘깁니다.
public struct GoogleSignInCancelled: Error, Sendable {
    public init() {}
}

/// 사용자가 Apple 로그인 화면을 닫은 실패입니다. 앱 타깃이 `ASAuthorizationError.canceled`를 이 값으로 옮겨 넘깁니다.
public struct AppleSignInCancelled: Error, Sendable {
    public init() {}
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

    /// `error`는 취소를 옮긴 `GoogleSignInCancelled`이거나 Google SDK가 준 오류 그대로입니다.
    public static func google(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        if error is GoogleSignInCancelled { return .failure(.providerCancelled) }
        if let error = error as NSError? {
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

    /// `error`는 취소를 옮긴 `AppleSignInCancelled`이거나 AuthenticationServices가 준 오류 그대로입니다.
    /// 성공이면 `identityToken`과 `authorizationCode`는 Apple이 준 UTF-8 바이트입니다.
    public static func apple(
        identityToken: Data?,
        authorizationCode: Data?,
        userID: String?,
        nonce: AppleNonce,
        error: (any Error)?
    ) -> DomainResult<ProviderCredential> {
        if error is AppleSignInCancelled { return .failure(.providerCancelled) }
        if let error = error as NSError? {
            return .failure(.providerFailed(provider: .apple, diagnostic: "\(error.domain)#\(error.code)"))
        }
        guard let identityToken = identityToken.flatMap({ String(data: $0, encoding: .utf8) }), !identityToken.isEmpty,
            let userID, !userID.isEmpty
        else { return .failure(.providerFailed(provider: .apple, diagnostic: "missing-id-token")) }
        // 코드가 없어도 로그인은 됩니다. 서버가 탈퇴 때 철회할 토큰을 받지 못할 뿐입니다.
        let code = authorizationCode.flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
        return .success(.apple(identityToken: identityToken, nonce: nonce, authorizationCode: code, userID: userID))
    }

    /// 실패 사유만 남깁니다.
    private static func kakaoDiagnostic(_ error: any Error) -> String {
        guard let error = error as? KakaoSDKError else { return String(describing: type(of: error)) }
        return "\(error.kind.rawValue)-\(error.reason)"
    }
}
