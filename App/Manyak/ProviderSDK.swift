import AuthenticationServices
import Foundation
import GoogleSignIn
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
import ManyakAuth
import ManyakCommon
import Synchronization
import UIKit

/// Google Sign-In, Kakao SDK와 Sign in with Apple을 감쌉니다. SDK와 AuthenticationServices 타입은 이 파일 밖으로 내보내지 않습니다.
///
/// 앱 조립 객체가 앱 시작 때 첫 화면과 URL 처리보다 먼저 하나만 만듭니다. 만들 때 키가 있는 SDK만 초기화합니다.
/// 제공자가 준 이메일, 이름과 사진은 읽지 않고 신원 증명만 꺼냅니다.
@MainActor
final class ProviderSDK: ProviderIdentity, ProviderLocalState {
    private let configuration: ProviderConfiguration
    private let presentingViewController: @MainActor () -> UIViewController?
    /// 카카오톡 로그인 중 복귀 URL을 받았는지입니다. 받지 않고 앱으로 돌아오면 로그인을 취소로 끝냅니다.
    private var hasKakaoTalkReturnURL = false
    /// 진행 중인 Apple 로그인입니다. 인증 컨트롤러는 위임 객체를 약하게 잡으므로 끝날 때까지 여기서 잡아 둡니다.
    private var appleAuthorization: AppleAuthorization?

    /// 앱이 다시 활성화된 뒤 복귀 URL을 기다리는 시간입니다. URL과 활성화 알림의 순서가 정해져 있지 않습니다.
    static let kakaoTalkReturnGrace: Duration = .seconds(1)

    #if DEBUG
        /// 화면 확인용 Debug 서버로 띄운 앱이 제공자 화면 없이 서버에 보내는 ID 토큰입니다. 출시 빌드에는 없습니다.
        var debugIdToken: String?
    #endif

    /// `presentingViewController`는 제공자 로그인 화면을 띄울 기준 화면을 현재 창에서 찾습니다.
    init(
        configuration: ProviderConfiguration,
        presentingViewController: @escaping @MainActor () -> UIViewController?
    ) {
        self.configuration = configuration
        self.presentingViewController = presentingViewController
        if let appKey = configuration.kakaoAppKey {
            KakaoSDK.initSDK(appKey: appKey)
        }
        if let google = configuration.google {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(
                clientID: google.clientID,
                serverClientID: google.serverClientID
            )
        }
    }

    /// 앱이 받은 URL이 제공자 로그인의 복귀이면 SDK에 넘기고 `true`입니다. `true`인 URL은 앱 열기 진입으로 해석하지 않습니다.
    func handle(_ url: URL) -> Bool {
        if configuration.kakaoAppKey != nil, AuthApi.isKakaoTalkLoginUrl(url) {
            // 기다리는 로그인이 없어 SDK가 받지 않은 복귀도 제공자 URL이므로 앱 진입으로 넘기지 않습니다.
            hasKakaoTalkReturnURL = true
            _ = AuthController.handleOpenUrl(url: url)
            return true
        }
        return configuration.google != nil && GIDSignIn.sharedInstance.handle(url)
    }

    /// 두 SDK가 이 기기에 남긴 로그인 상태를 지웁니다. 로그인 직후에도 지우므로 대개 지울 것이 없지만 종료마다 둘 다 실행합니다.
    /// 카카오는 원격 로그아웃 없이 로컬 토큰만 지웁니다. 서버에 보낸 것은 ID 토큰뿐이라 카카오 세션을 이어 쓰지 않습니다.
    /// Apple 로그인은 이 기기에 남기는 로그인 상태가 없습니다.
    func clearLocalState() -> Bool {
        GIDSignIn.sharedInstance.signOut()
        TokenManager.manager.deleteToken()
        // 두 SDK 모두 지우기 결과를 돌려주지 않아 남은 상태를 다시 읽어 판정합니다.
        return GIDSignIn.sharedInstance.currentUser == nil && TokenManager.manager.getToken() == nil
    }

    func credential(for provider: AuthProvider) async -> DomainResult<ProviderCredential> {
        #if DEBUG
            // Apple 본문에는 nonce가 필요해 정해 둔 ID 토큰으로 바꾸지 않습니다.
            if let debugIdToken, provider != .apple { return .success(.idToken(debugIdToken)) }
        #endif
        return switch provider {
        case .google: await googleIdToken().map(ProviderCredential.idToken)
        case .kakao: await kakaoIdToken().map(ProviderCredential.idToken)
        case .apple: await appleCredential()
        }
    }

    /// 요청마다 새 nonce를 만들어 해시를 Apple 요청에 넣습니다. 이메일만 요청하고 이름은 요청하지 않습니다.
    /// 이메일은 서버가 identityToken에서 읽으므로 여기서 읽지 않습니다.
    private func appleCredential() async -> DomainResult<ProviderCredential> {
        guard let window = presentingViewController()?.view.window else {
            return .failure(.providerFailed(provider: .apple, diagnostic: "no-presenter"))
        }
        let nonce = AppleNonce.random()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email]
        request.nonce = nonce.hashed
        let authorization = AppleAuthorization(window: window, nonce: nonce)
        appleAuthorization = authorization
        defer { appleAuthorization = nil }
        return await authorization.perform(request)
    }

    private func googleIdToken() async -> DomainResult<String> {
        guard configuration.google != nil else { return .failure(.providerNotConfigured(provider: .google)) }
        guard let presenter = presentingViewController() else {
            return .failure(.providerFailed(provider: .google, diagnostic: "no-presenter"))
        }
        let signIn = GIDSignIn.sharedInstance
        // 이전 로그인 복원 없이 SDK 로그인 화면에서 새 ID 토큰을 받습니다.
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<DomainResult<String>, Never>) in
            signIn.signIn(withPresenting: presenter) { @Sendable result, error in
                continuation.resume(
                    returning: Self.googleResult(idToken: result?.user.idToken?.tokenString, error: error)
                )
            }
        }
        // SDK는 받은 계정의 이메일, 이름과 사진을 자기 Keychain 항목에 남깁니다. ID 토큰만 쓰므로 바로 지웁니다.
        signIn.signOut()
        return result
    }

    /// 카카오톡 앱 로그인을 먼저 시도합니다.
    private func kakaoIdToken() async -> DomainResult<String> {
        guard configuration.kakaoAppKey != nil else { return .failure(.providerNotConfigured(provider: .kakao)) }
        let result = await ProviderSDKResult.kakaoIdToken(
            talk: { await kakaoTalkIdToken() },
            account: {
                await withCheckedContinuation { continuation in
                    UserApi.shared.loginWithKakaoAccount { @Sendable token, error in
                        continuation.resume(returning: Self.kakaoResult(idToken: token?.idToken, error: error))
                    }
                }
            }
        )
        // SDK는 받은 토큰을 ID 토큰째 자기 저장소에 남깁니다. ID 토큰의 클레임에 프로필이 실릴 수 있어 바로 지웁니다.
        TokenManager.manager.deleteToken()
        return result
    }

    /// 카카오톡이 없으면 SDK가 웹 링크로 Safari를 열고 끝나지 않으므로 SDK와 같은 주소로 먼저 확인합니다.
    /// 카카오톡에서 로그인을 마치지 않고 돌아오면 SDK가 결과를 주지 않아 활성화 뒤 복귀 URL이 없으면 취소로 끝냅니다.
    private func kakaoTalkIdToken() async -> DomainResult<String> {
        guard let talk = URL(string: Urls.compose(.TalkAuth, path: Paths.authTalk)),
            UIApplication.shared.canOpenURL(talk)
        else { return .failure(.providerFailed(provider: .kakao, diagnostic: "talk-unavailable")) }
        hasKakaoTalkReturnURL = false
        var observer: (any NSObjectProtocol)?
        defer { observer.map(NotificationCenter.default.removeObserver) }
        return await withCheckedContinuation { continuation in
            let finish = ResumeOnce(continuation)
            observer = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: Self.kakaoTalkReturnGrace)
                    guard let self, !self.hasKakaoTalkReturnURL, UIApplication.shared.applicationState == .active
                    else { return }
                    finish.resume(.failure(.providerCancelled))
                }
            }
            UserApi.shared.loginWithKakaoTalk { @Sendable token, error in
                finish.resume(Self.kakaoResult(idToken: token?.idToken, error: error))
            }
        }
    }

    /// 취소는 SDK 상수로 가려 넘깁니다. SDK가 상수를 바꿔도 취소 판정이 따라갑니다.
    private nonisolated static func googleResult(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        let nsError = error as NSError?
        let isCancelled =
            nsError?.domain == kGIDSignInErrorDomain && nsError?.code == GIDSignInError.Code.canceled.rawValue
        return ProviderSDKResult.google(idToken: idToken, error: isCancelled ? GoogleSignInCancelled() : error)
    }

    /// SDK 오류를 종류와 사유 이름만 남긴 값으로 옮겨 넘깁니다. SDK 오류가 아니면 그대로 넘깁니다.
    private nonisolated static func kakaoResult(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        let converted: (any Error)? =
            switch error as? SdkError {
            // 취소는 SDK의 case로 가려 넘깁니다. SDK가 case 이름을 바꾸면 여기서 컴파일이 깨져 알 수 있습니다.
            case .ClientFailed(.Cancelled, _): KakaoSDKError.cancelled
            case .ClientFailed(let reason, _): KakaoSDKError(kind: .client, reason: "\(reason)")
            case .ApiFailed(let reason, _): KakaoSDKError(kind: .api, reason: "\(reason)")
            case .AuthFailed(let reason, _): KakaoSDKError(kind: .auth, reason: "\(reason)")
            case .AppsFailed(let reason, _): KakaoSDKError(kind: .apps, reason: "\(reason)")
            case nil: error
            }
        return ProviderSDKResult.kakao(idToken: idToken, error: converted)
    }
}

/// 결과를 한 번만 넘깁니다. 카카오톡 복귀 판정과 SDK 결과 가운데 먼저 온 쪽만 씁니다.
private final class ResumeOnce: Sendable {
    private let continuation: Mutex<CheckedContinuation<DomainResult<String>, Never>?>

    init(_ continuation: CheckedContinuation<DomainResult<String>, Never>) {
        self.continuation = Mutex(continuation)
    }

    func resume(_ result: DomainResult<String>) {
        continuation.withLock { pending in
            pending?.resume(returning: result)
            pending = nil
        }
    }
}

/// Apple 로그인 화면 한 번의 위임 객체입니다. 결과를 SDK 타입 없는 증명으로 바꿔 한 번만 넘깁니다.
@MainActor
private final class AppleAuthorization: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding
{
    private let window: UIWindow
    private let nonce: AppleNonce
    private var continuation: CheckedContinuation<DomainResult<ProviderCredential>, Never>?
    /// 화면이 떠 있는 동안 컨트롤러가 먼저 풀려 결과가 오지 않는 일을 막으려고 끝날 때까지 잡아 둡니다.
    private var controller: ASAuthorizationController?

    init(window: UIWindow, nonce: AppleNonce) {
        self.window = window
        self.nonce = nonce
    }

    func perform(_ request: ASAuthorizationAppleIDRequest) async -> DomainResult<ProviderCredential> {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        window
    }

    /// 이름과 이메일은 읽지 않습니다.
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        finish(
            ProviderSDKResult.apple(
                identityToken: credential?.identityToken,
                authorizationCode: credential?.authorizationCode,
                userID: credential?.user,
                nonce: nonce,
                error: nil
            )
        )
    }

    /// 취소는 AuthenticationServices의 오류 코드로 가려 넘깁니다.
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        let isCancelled = (error as? ASAuthorizationError)?.code == .canceled
        finish(
            ProviderSDKResult.apple(
                identityToken: nil,
                authorizationCode: nil,
                userID: nil,
                nonce: nonce,
                error: isCancelled ? AppleSignInCancelled() : error
            )
        )
    }

    private func finish(_ result: DomainResult<ProviderCredential>) {
        continuation?.resume(returning: result)
        continuation = nil
        controller = nil
    }
}

/// Apple 로그인 인증 상태를 AuthenticationServices로 묻습니다.
struct SystemAppleCredentialStates: AppleCredentialStates {
    func isRevoked(userID: String) async -> Bool {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in
                continuation.resume(returning: state == .revoked)
            }
        }
    }

    func revocations() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                let name = ASAuthorizationAppleIDProvider.credentialRevokedNotification
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
