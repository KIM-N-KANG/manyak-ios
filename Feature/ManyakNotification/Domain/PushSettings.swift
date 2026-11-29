import Foundation
import ManyakCommon
import ManyakNetwork

/// 서버의 알림 수신 동의 세 값입니다. 저장은 세 값을 통째로 바꿉니다. 기기 권한과 다른 값입니다.
public struct PushSettings: Equatable, Sendable, Codable {
    public var servicePush: Bool
    public var marketingPush: Bool
    public var marketingNightPush: Bool
}

/// 설정 화면의 스위치입니다.
public enum PushSettingKind: Sendable {
    case service
    case marketing
    case night
}

extension PushSettings {
    /// 스위치 한 번의 다음 값입니다. 광고를 끄면 야간도 끄고, 광고를 켤 때 야간은 켜지 않습니다.
    /// 광고가 꺼진 동안의 야간은 바꾸지 않습니다(`nil`).
    func toggling(_ kind: PushSettingKind) -> PushSettings? {
        var next = self
        switch kind {
        case .service:
            next.servicePush.toggle()
        case .marketing:
            next.marketingPush.toggle()
            if !next.marketingPush { next.marketingNightPush = false }
        case .night:
            guard marketingPush else { return nil }
            next.marketingNightPush.toggle()
        }
        return next
    }
}

/// 광고와 야간 동의의 처리 결과 알림창 내용입니다. 일시는 의사를 표시한 순간의 기기 시각입니다.
public struct ConsentNotice: Equatable, Sendable {
    public enum Change: Equatable, Sendable {
        case marketingOn
        case marketingOff
        case nightOn
        case nightOff
    }

    public let change: Change
    public let at: Date

    /// 설정 스위치의 결과입니다. 서비스 알림은 동의 대상이 아니라 알리지 않습니다.
    static func after(_ kind: PushSettingKind, saved: PushSettings, at date: Date) -> ConsentNotice? {
        switch kind {
        case .service: nil
        case .marketing: ConsentNotice(change: saved.marketingPush ? .marketingOn : .marketingOff, at: date)
        case .night: ConsentNotice(change: saved.marketingNightPush ? .nightOn : .nightOff, at: date)
        }
    }
}

protocol PushSettingsRequesting: Sendable {
    func settings() async throws(CancellationError) -> DomainResult<PushSettings>
    func save(_ settings: PushSettings) async throws(CancellationError) -> DomainResult<PushSettings>
}

/// `GET`과 `PUT users/me/push-settings`입니다.
public struct PushSettingsAPI: PushSettingsRequesting {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func settings() async throws(CancellationError) -> DomainResult<PushSettings> {
        try await client.send(HTTPRequest(.get, "users/me/push-settings"), decoding: PushSettings.self)
    }

    func save(_ settings: PushSettings) async throws(CancellationError) -> DomainResult<PushSettings> {
        try await client.send(HTTPRequest(.put, "users/me/push-settings", body: settings), decoding: PushSettings.self)
    }
}
