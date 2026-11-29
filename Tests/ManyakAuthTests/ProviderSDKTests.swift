import Foundation
import ManyakCommon
import Synchronization
import Testing

@testable import ManyakAuth

@Suite("제공자 설정")
struct ProviderConfigurationTests {
    private static let clientID = "123-abc.apps.googleusercontent.com"

    private func info(
        google: String = clientID,
        server: String = "456-def.apps.googleusercontent.com",
        kakao: String = "abc123",
        schemes: [String] = ["com.googleusercontent.apps.123-abc", "kakaoabc123"]
    ) -> [String: Any] {
        [
            "ManyakGoogleIOSClientID": google,
            "ManyakGoogleServerClientID": server,
            "ManyakKakaoNativeAppKey": kakao,
            "CFBundleURLTypes": schemes.map { ["CFBundleURLSchemes": [$0]] },
        ]
    }

    @Test("키와 복귀 URL 스킴이 모두 있으면 두 제공자를 설정한다")
    func configured() {
        let configuration = ProviderConfiguration(infoDictionary: info())

        #expect(
            configuration.google
                == .init(clientID: Self.clientID, serverClientID: "456-def.apps.googleusercontent.com")
        )
        #expect(configuration.kakaoAppKey == "abc123")
    }

    @Test("키가 비면 설정하지 않는다")
    func emptyKeys() {
        let configuration = ProviderConfiguration(infoDictionary: info(google: "", kakao: " "))

        #expect(configuration.google == nil)
        #expect(configuration.kakaoAppKey == nil)
    }

    @Test("서버 클라이언트 ID가 없으면 ID 토큰의 대상을 정할 수 없어 Google을 설정하지 않는다")
    func missingServerClientID() {
        #expect(ProviderConfiguration(infoDictionary: info(server: "")).google == nil)
    }

    @Test("키에 맞는 복귀 URL 스킴이 등록되지 않으면 설정하지 않는다")
    func missingSchemes() {
        let configuration = ProviderConfiguration(
            infoDictionary: info(schemes: ["com.googleusercontent.apps.unconfigured", "kakaounconfigured"])
        )

        #expect(configuration.google == nil)
        #expect(configuration.kakaoAppKey == nil)
    }

    @Test("URL 스킴은 대소문자를 구분하지 않는다")
    func schemeCaseInsensitive() {
        let configuration = ProviderConfiguration(
            infoDictionary: info(
                google: "123-ABC.apps.googleusercontent.com",
                schemes: ["com.googleusercontent.apps.123-abc", "KAKAOABC123"]
            )
        )

        #expect(configuration.google?.clientID == "123-ABC.apps.googleusercontent.com")
        #expect(configuration.kakaoAppKey == "abc123")
    }
}

@Suite("제공자 SDK 결과")
@MainActor
struct ProviderSDKResultTests {
    @Test("카카오톡 로그인이 취소 외 이유로 실패하면 카카오 계정 로그인으로 넘긴다")
    func kakaoFallsBackToAccount() async {
        let result = await ProviderSDKResult.kakaoIdToken(
            talk: { .failure(.providerFailed(provider: .kakao, diagnostic: "client-NotSupported")) },
            account: { .success("id-token-account") }
        )

        #expect(result == .success("id-token-account"))
    }

    @Test("카카오톡 로그인을 취소하면 카카오 계정 로그인으로 넘기지 않는다")
    func kakaoCancelDoesNotFallBack() async {
        let accountCalls = Mutex(0)

        let result = await ProviderSDKResult.kakaoIdToken(
            talk: { .failure(.providerCancelled) },
            account: {
                accountCalls.withLock { $0 += 1 }
                return .success("id-token-account")
            }
        )

        #expect(result == .failure(.providerCancelled))
        #expect(accountCalls.withLock { $0 } == 0)
    }

    @Test("카카오톡 로그인이 성공하면 그 ID 토큰을 쓴다")
    func kakaoTalkSuccess() async {
        let result = await ProviderSDKResult.kakaoIdToken(
            talk: { .success("id-token-talk") },
            account: { .success("id-token-account") }
        )

        #expect(result == .success("id-token-talk"))
    }

    @Test("카카오 로그인 화면을 닫으면 취소이고 그 밖의 SDK 실패는 종류와 사유만 남긴 제공자 실패다")
    func kakaoErrors() {
        #expect(
            ProviderSDKResult.kakao(idToken: nil, error: KakaoSDKError(kind: .client, reason: "Cancelled"))
                == .failure(.providerCancelled)
        )
        #expect(
            ProviderSDKResult.kakao(idToken: nil, error: KakaoSDKError(kind: .client, reason: "NotSupported"))
                == .failure(.providerFailed(provider: .kakao, diagnostic: "client-NotSupported"))
        )
        #expect(
            ProviderSDKResult.kakao(idToken: nil, error: KakaoSDKError(kind: .api, reason: "Cancelled"))
                == .failure(.providerFailed(provider: .kakao, diagnostic: "api-Cancelled"))
        )
    }

    @Test("카카오 SDK 오류가 아닌 실패는 오류 타입 이름만 남긴다")
    func kakaoNonSDKError() {
        #expect(
            ProviderSDKResult.kakao(idToken: nil, error: CancellationError())
                == .failure(.providerFailed(provider: .kakao, diagnostic: "CancellationError"))
        )
    }

    @Test("ID 토큰 없는 성공은 제공자 실패다")
    func missingIdToken() {
        #expect(
            ProviderSDKResult.kakao(idToken: nil, error: nil)
                == .failure(.providerFailed(provider: .kakao, diagnostic: "missing-id-token"))
        )
        #expect(
            ProviderSDKResult.google(idToken: nil, error: nil)
                == .failure(.providerFailed(provider: .google, diagnostic: "missing-id-token"))
        )
    }

    @Test("Google 로그인 화면을 닫으면 취소이고 그 밖의 SDK 실패는 제공자 실패다")
    func googleErrors() {
        let cancelled = NSError(domain: "com.google.GIDSignIn", code: -5)
        let keychain = NSError(domain: "com.google.GIDSignIn", code: -2)

        #expect(ProviderSDKResult.google(idToken: nil, error: cancelled) == .failure(.providerCancelled))
        #expect(
            ProviderSDKResult.google(idToken: nil, error: keychain)
                == .failure(.providerFailed(provider: .google, diagnostic: "com.google.GIDSignIn#-2"))
        )
        #expect(ProviderSDKResult.google(idToken: "id-token-1", error: nil) == .success("id-token-1"))
    }
}
