import Foundation
import GoogleSignIn
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
import ManyakCommon
import Synchronization
import UIKit

/// 제공자에게서 서버로 보낼 ID 토큰을 받는 포트입니다. 테스트는 SDK 없이 대역을 넣습니다.
protocol ProviderIdentity: Sendable {
    func idToken(for provider: AuthProvider) async -> DomainResult<String>
}

/// Google Sign-In과 Kakao SDK를 감쌉니다. SDK 타입은 이 파일 밖으로 내보내지 않습니다.
///
/// 앱 조립 객체가 앱 시작 때 첫 화면과 URL 처리보다 먼저 하나만 만듭니다. 만들 때 키가 있는 SDK만 초기화합니다.
/// 제공자가 준 이메일, 이름과 사진은 읽지 않고 ID 토큰만 꺼냅니다.
@MainActor
public final class ProviderSDK: ProviderIdentity {
    private let configuration: ProviderConfiguration
    private let presentingViewController: @MainActor () -> UIViewController?
    /// 카카오톡 로그인 중 복귀 URL을 받았는지입니다. 받지 않고 앱으로 돌아오면 로그인을 취소로 끝냅니다.
    private var hasKakaoTalkReturnURL = false

    /// 앱이 다시 활성화된 뒤 복귀 URL을 기다리는 시간입니다. URL과 활성화 알림의 순서가 정해져 있지 않습니다.
    static let kakaoTalkReturnGrace: Duration = .seconds(1)

    #if DEBUG
        /// 화면 확인용 Debug 서버로 띄운 앱이 제공자 화면 없이 서버에 보내는 ID 토큰입니다. 출시 빌드에는 없습니다.
        public var debugIdToken: String?
    #endif

    /// `presentingViewController`는 제공자 로그인 화면을 띄울 기준 화면을 현재 창에서 찾습니다.
    public init(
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
    public func handle(_ url: URL) -> Bool {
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
    func clearLocalState() -> Bool {
        GIDSignIn.sharedInstance.signOut()
        TokenManager.manager.deleteToken()
        // 두 SDK 모두 지우기 결과를 돌려주지 않아 남은 상태를 다시 읽어 판정합니다.
        return GIDSignIn.sharedInstance.currentUser == nil && TokenManager.manager.getToken() == nil
    }

    func idToken(for provider: AuthProvider) async -> DomainResult<String> {
        #if DEBUG
            if let debugIdToken { return .success(debugIdToken) }
        #endif
        return switch provider {
        case .google: await googleIdToken()
        case .kakao: await kakaoIdToken()
        }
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
        let result = await Self.kakaoIdToken(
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

    /// 카카오톡 로그인이 취소 외 이유로 실패하면 카카오 계정 로그인으로 넘깁니다.
    /// 취소를 넘기면 사용자가 로그인을 그만둘 방법이 없어 취소는 그대로 돌려줍니다.
    static func kakaoIdToken(
        talk: () async -> DomainResult<String>,
        account: () async -> DomainResult<String>
    ) async -> DomainResult<String> {
        switch await talk() {
        case .success(let idToken): .success(idToken)
        case .failure(.providerCancelled): .failure(.providerCancelled)
        case .failure: await account()
        }
    }

    nonisolated static func googleResult(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        if let error = error as NSError? {
            if error.domain == kGIDSignInErrorDomain, error.code == GIDSignInError.Code.canceled.rawValue {
                return .failure(.providerCancelled)
            }
            return .failure(.providerFailed(provider: .google, diagnostic: "\(error.domain)#\(error.code)"))
        }
        guard let idToken else { return .failure(.providerFailed(provider: .google, diagnostic: "missing-id-token")) }
        return .success(idToken)
    }

    nonisolated static func kakaoResult(idToken: String?, error: (any Error)?) -> DomainResult<String> {
        if let error {
            if case .ClientFailed(.Cancelled, _) = error as? SdkError {
                return .failure(.providerCancelled)
            }
            return .failure(.providerFailed(provider: .kakao, diagnostic: kakaoDiagnostic(error)))
        }
        // OIDC가 꺼진 카카오 앱은 토큰을 주지만 ID 토큰이 비어 서버 로그인을 할 수 없습니다.
        guard let idToken else { return .failure(.providerFailed(provider: .kakao, diagnostic: "missing-id-token")) }
        return .success(idToken)
    }

    /// 실패 사유만 남깁니다. SDK 메시지에는 서버 응답 내용이 들어갈 수 있어 싣지 않습니다.
    private nonisolated static func kakaoDiagnostic(_ error: any Error) -> String {
        switch error as? SdkError {
        case .ClientFailed(let reason, _): "client-\(reason)"
        case .ApiFailed(let reason, _): "api-\(reason)"
        case .AuthFailed(let reason, _): "auth-\(reason)"
        case .AppsFailed(let reason, _): "apps-\(reason)"
        case nil: String(describing: type(of: error))
        }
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
