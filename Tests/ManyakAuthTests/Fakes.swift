import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

@testable import ManyakAuth

/// 테스트마다 비어 있는 suite에 둔 Apple 세션 표시입니다.
func makeAppleSignInRecord() -> AppleSignInRecord {
    let name = "test.apple.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: name) else { preconditionFailure("suite를 열지 못했습니다.") }
    defaults.removePersistentDomain(forName: name)
    return AppleSignInRecord(defaults: defaults)
}

/// 메모리에 항목 하나를 두는 토큰 저장 대역입니다. 읽기와 쓰기 결과를 바꿀 수 있습니다.
final class FakeTokenStorage: TokenStorage {
    private struct Box {
        var item: TokenReadResult = .absent
        var writeSucceeds = true
        var readCount = 0
    }

    private let box: Mutex<Box>

    init(_ item: TokenReadResult = .absent) {
        box = Mutex(Box(item: item))
    }

    var item: TokenReadResult {
        box.withLock { $0.item }
    }

    var readCount: Int {
        box.withLock { $0.readCount }
    }

    func setItem(_ item: TokenReadResult) {
        box.withLock { $0.item = item }
    }

    func setWriteSucceeds(_ succeeds: Bool) {
        box.withLock { $0.writeSucceeds = succeeds }
    }

    func read() -> TokenReadResult {
        box.withLock { box in
            box.readCount += 1
            return box.item
        }
    }

    func write(_ tokens: StoredTokens) -> Bool {
        box.withLock { box in
            guard box.writeSucceeds else { return false }
            box.item = .available(tokens)
            return true
        }
    }

    func delete() -> Bool {
        box.withLock { $0.item = .absent }
        return true
    }
}

struct FakeDeviceIds: DeviceIdAccess {
    func deviceId() async -> String? {
        "device-1"
    }
}

struct FakeSessionIds: SessionIdAccess {
    func currentSessionId() -> Int64? {
        nil
    }
}

func makeClient(_ stub: HTTPStub) -> HTTPClient {
    HTTPClient(
        configuration: HTTPConfiguration(
            baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
            appVersion: "1.0.0"
        ),
        session: stub.session,
        deviceIds: FakeDeviceIds(),
        sessionIds: FakeSessionIds()
    )
}

/// 재발급 응답 본문입니다.
func tokenJSON(access: String, refresh: String, expiresIn: Int = 1800) -> HTTPStub.Response {
    .json(
        #"{"accessToken":"\#(access)","refreshToken":"\#(refresh)","expiresIn":\#(expiresIn),"tokenType":"Bearer","isNewUser":false}"#
    )
}

func isRefresh(_ request: URLRequest) -> Bool {
    request.url?.path() == "/api/v1/auth/token/refresh"
}

/// 요청 본문의 refresh 토큰입니다.
func refreshTokenSent(in request: URLRequest) -> String? {
    guard let body = request.httpBody else { return nil }
    return (try? JSONSerialization.jsonObject(with: body) as? [String: String])?["refreshToken"]
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
