import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakAuth

@Suite("토큰 포트와 재발급")
struct SessionTokenProviderTests {
    private let clock = ManualClock()
    private let storage = FakeTokenStorage()
    private let gate: SessionGate
    private let vault: SessionTokenVault
    /// 테스트를 시작할 때 저장돼 있던 토큰입니다.
    private let original: StoredTokens

    init() {
        gate = SessionGate(clock: clock)
        vault = SessionTokenVault(storage: storage)
        original = StoredTokens(
            accessToken: "access-1",
            refreshToken: "refresh-1",
            expiresIn: 1800,
            receivedAt: clock.now().timeIntervalSince1970
        )
        storage.setItem(.available(original))
    }

    private func stored(access: String, refresh: String, expiresIn: Int64 = 1800) -> StoredTokens {
        StoredTokens(
            accessToken: access,
            refreshToken: refresh,
            expiresIn: expiresIn,
            receivedAt: clock.now().timeIntervalSince1970
        )
    }

    private func provider(_ stub: HTTPStub) -> SessionTokenProvider {
        SessionTokenProvider(gate: gate, vault: vault, client: makeClient(stub), clock: clock)
    }

    /// 지금 세대에서 보낸 종료 요청이고 없으면 `nil`입니다.
    /// 종료를 요청한 세대는 새 작업을 받지 않으므로 작업을 시작할 수 있으면 요청이 없습니다.
    private func terminationRequest() async -> SessionEndNotice? {
        guard await gate.begin() == nil else { return nil }
        var requests = gate.terminationRequests.makeAsyncIterator()
        return await requests.next()?.notice
    }

    @Test("만료까지 여유가 있으면 요청 없이 저장된 토큰을 현재 세대로 돌려준다")
    func returnsFreshToken() async throws {
        let stub = HTTPStub { _ in .init(status: 500) }

        let token = try await provider(stub).accessToken().get()

        #expect(token == AccessToken(value: "access-1", generation: 0))
        #expect(stub.requests.isEmpty)
    }

    @Test("만료가 임박하면 요청 전에 재발급하고 새 토큰 쌍을 저장한다")
    func refreshesBeforeExpiry() async throws {
        let stub = HTTPStub { _ in tokenJSON(access: "access-2", refresh: "refresh-2") }
        clock.advance(by: .seconds(1741))

        let token = try await provider(stub).accessToken().get()

        #expect(token.value == "access-2")
        #expect(stub.requests.map(refreshTokenSent) == ["refresh-1"])
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(storage.item == .available(stored(access: "access-2", refresh: "refresh-2")))
    }

    @Test("동시에 401을 받은 요청들은 재발급 하나를 함께 기다리고 새 토큰으로 한 번씩 재전송한다")
    func singleRefreshForConcurrentUnauthorized() async throws {
        let latch = Latch()
        let stub = HTTPStub { request in
            if isRefresh(request) {
                await latch.wait()
                return tokenJSON(access: "access-2", refresh: "refresh-2")
            }
            return request.value(forHTTPHeaderField: "Authorization") == "Bearer access-2"
                ? .init(status: 204) : .json(#"{"code":"UNAUTHORIZED"}"#, status: 401)
        }
        let client = AuthorizedHTTPClient(client: makeClient(stub), tokens: provider(stub))

        let sends = (0..<3).map { _ in Task { try await client.send(HTTPRequest(.post, "chats/a/messages")) } }
        #expect(await waitUntil { stub.requests.contains(where: isRefresh) && stub.requests.count == 4 })
        // 401을 받은 나머지 요청이 진행 중 재발급을 기다리기 시작할 시간을 줍니다.
        try await Task.sleep(for: .milliseconds(100))
        latch.open()
        for send in sends {
            #expect(try await send.value.failure == nil)
        }

        #expect(stub.requests.filter(isRefresh).count == 1)
        #expect(stub.requests.filter { !isRefresh($0) }.count == 6)
    }

    @Test("만료가 임박한 토큰으로 동시에 요청해도 재발급은 하나다")
    func singleRefreshForConcurrentExpiry() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return tokenJSON(access: "access-2", refresh: "refresh-2")
        }
        let provider = provider(stub)
        clock.advance(by: .seconds(1741))

        let requests = (0..<3).map { _ in Task { try await provider.accessToken() } }
        #expect(await waitUntil { stub.requests.count == 1 })
        try await Task.sleep(for: .milliseconds(100))
        latch.open()
        for request in requests {
            #expect(try await request.value.get().value == "access-2")
        }

        #expect(stub.requests.count == 1)
    }

    @Test("401을 받은 토큰이 이미 교체됐으면 재발급 없이 현재 토큰을 돌려준다")
    func returnsReplacedToken() async throws {
        let stub = HTTPStub { _ in .init(status: 500) }
        storage.setItem(.available(stored(access: "access-2", refresh: "refresh-2")))

        let token = try await provider(stub).accessToken(
            afterUnauthorized: AccessToken(value: "access-1", generation: 0)
        ).get()

        #expect(token.value == "access-2")
        #expect(stub.requests.isEmpty)
    }

    @Test("다른 세대의 토큰으로 받은 401은 재발급하지 않고 unauthorized다")
    func rejectsOtherGeneration() async throws {
        let stub = HTTPStub { _ in tokenJSON(access: "access-2", refresh: "refresh-2") }

        let result = try await provider(stub).accessToken(
            afterUnauthorized: AccessToken(value: "access-1", generation: 7)
        )

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.isEmpty)
    }

    @Test("재발급이 5xx나 연결 실패로 끝나면 세션과 토큰을 유지하고 그 실패만 돌려준다")
    func keepsSessionOnTransientFailure() async throws {
        let failures: [(HTTPStub.Handler, DomainError)] = [
            (
                { _ in .json(#"{"code":"INTERNAL"}"#, status: 503) },
                .server(status: 503, code: "INTERNAL", requestId: nil)
            ),
            ({ _ in throw URLError(.notConnectedToInternet) }, .network),
        ]
        clock.advance(by: .seconds(1741))
        for (handler, expected) in failures {
            let stub = HTTPStub(handler: handler)
            let result = try await provider(stub).accessToken()

            #expect(result.failure == expected)
        }

        #expect(storage.item == .available(original))
        #expect(await terminationRequest() == nil)
    }

    @Test(
        "재발급의 401은 재인증 필요, 403은 계정 정지로 종료를 요청한다",
        arguments: [
            (401, SessionEndNotice.reauthenticationRequired), (403, .accountSuspended),
        ]
    )
    func requestsTerminationOnRejectedRefresh(status: Int, notice: SessionEndNotice) async throws {
        let stub = HTTPStub { _ in .json(#"{"code":"X"}"#, status: status) }
        let rejected = AccessToken(value: "access-1", generation: 0)

        let provider = provider(stub)

        let result = try await provider.accessToken(afterUnauthorized: rejected)
        let next = try await provider.accessToken(afterUnauthorized: rejected)

        #expect(result.failure == .unauthorized)
        #expect(next.failure == .unauthorized)
        #expect(stub.requests.count == 1)
        #expect(await terminationRequest() == notice)
    }

    @Test("회전한 토큰을 저장하지 못하면 종료를 요청하고 이전 refresh 토큰을 다시 쓰지 않는다")
    func abandonsTokensWhenWriteFails() async throws {
        let stub = HTTPStub { _ in tokenJSON(access: "access-2", refresh: "refresh-2") }
        let provider = provider(stub)
        storage.setWriteSucceeds(false)
        clock.advance(by: .seconds(1741))

        let first = try await provider.accessToken()
        let second = try await provider.accessToken()

        #expect(first.failure == .unauthorized)
        #expect(second.failure == .unauthorized)
        #expect(stub.requests.count == 1)
        #expect(vault.refreshTokenForServerLogout() == "refresh-2")
        #expect(await terminationRequest() == .tokenPersistenceFailed)
    }

    @Test("재발급 중 장벽이 닫히면 재발급을 취소하고 새 토큰을 저장하지 않는다")
    func dropsRefreshWhenBarrierCloses() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return tokenJSON(access: "access-2", refresh: "refresh-2")
        }
        let provider = provider(stub)
        clock.advance(by: .seconds(1741))

        let request = Task { try await provider.accessToken() }
        #expect(await waitUntil { !stub.requests.isEmpty })
        await gate.closeBarrier()

        #expect(try await request.value.failure == .unauthorized)
        #expect(storage.item == .available(original))
        latch.open()
    }

    @Test("손상된 토큰은 재인증 필요로 종료를 요청하고 읽기 실패는 세션을 끝내지 않는다")
    func handlesUnusableItem() async throws {
        let stub = HTTPStub { _ in .init(status: 500) }
        storage.setItem(.unreadable)
        #expect(try await provider(stub).accessToken().failure == .unknown)
        #expect(await terminationRequest() == nil)

        storage.setItem(.corrupt)
        #expect(try await provider(stub).accessToken().failure == .unauthorized)
        #expect(await terminationRequest() == .reauthenticationRequired)
        #expect(stub.requests.isEmpty)
    }

    @Test("Keychain은 한 번 읽고 그 뒤로는 이 프로세스가 아는 값을 쓴다")
    func readsKeychainOnce() async throws {
        let provider = provider(HTTPStub { _ in .init(status: 500) })

        _ = try await provider.accessToken()
        _ = try await provider.accessToken()

        #expect(storage.readCount == 1)
    }

    @Test("로그인 토큰 반영은 저장에 성공했을 때만 회원을 공개하고 종료가 시작됐으면 저장하지 않는다")
    func adoptsSignedInTokens() async throws {
        storage.setItem(.absent)
        let provider = provider(HTTPStub { _ in .init(status: 500) })
        let issued = IssuedTokens(accessToken: "access-9", refreshToken: "refresh-9", expiresIn: 1800)

        storage.setWriteSucceeds(false)
        #expect(await provider.adopt(issued, for: try #require(await gate.begin())) == .writeFailed)
        #expect(await gate.state == .pending)

        storage.setWriteSucceeds(true)
        #expect(await provider.adopt(issued, for: try #require(await gate.begin())) == .stored)
        #expect(await gate.state == .member)
        #expect(try await provider.accessToken().get().value == "access-9")

        let stale = try #require(await gate.begin())
        await gate.closeBarrier()
        _ = vault.clear()
        #expect(await provider.adopt(issued, for: stale) == .sessionEnded)
        #expect(storage.item == .absent)
    }
}
