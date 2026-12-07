import Foundation
import ManyakCommon
import ManyakNetwork

/// 인증 요청 계층에 토큰을 주는 재발급 액터입니다. 앱 전체에서 하나만 만듭니다.
///
/// 만료가 임박했거나 401을 받은 토큰이 현재 토큰이면 재발급합니다. 진행 중인 재발급은 세대마다 하나이고
/// 동시에 들어온 요청은 같은 결과를 기다립니다. 서버는 유예 시간이 지나 이미 회전한 refresh 토큰을 다시 받으면 세션을 폐기하므로
/// 재발급이 둘 동시에 나가면 회원이 예고 없이 로그아웃됩니다.
public actor SessionTokenProvider: AccessTokenProvider {
    private let session: SessionTokens
    private var inFlight: (generation: UInt64, task: Task<DomainResult<String>, Never>)?

    /// 재발급은 무인증 `client`로 보냅니다. 인증 클라이언트로 보내면 재발급의 401이 다시 재발급을 부릅니다.
    public init(gate: SessionGate, vault: SessionTokenVault, client: HTTPClient, clock: any AppClock) {
        session = SessionTokens(gate: gate, vault: vault, client: client, clock: clock)
    }

    public func accessToken() async throws(CancellationError) -> DomainResult<AccessToken> {
        guard let work = await session.gate.begin() else { return .failure(.unauthorized) }
        return try await token(for: work, rejected: nil)
    }

    public func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken> {
        guard let work = await session.gate.begin(), work.generation == rejected.generation else {
            return .failure(.unauthorized)
        }
        return try await token(for: work, rejected: rejected.value)
    }

    /// 로그인과 가입 완료가 받은 토큰을 저장하고 회원을 공개합니다. 저장과 공개는 같은 격리 안에서 합니다.
    /// `beforePublishing`은 같은 격리 안에서 세대가 현재일 때만 공개 직전에 부릅니다.
    /// `writeFailed`이면 서버 세션은 이미 생겼으므로 호출자가 저장하지 못한 refresh 토큰으로 서버 로그아웃을 시도합니다.
    func adopt(
        _ issued: IssuedTokens,
        for work: SessionWork,
        beforePublishing: @escaping @Sendable () -> Void = {}
    ) async -> TokenPersistence {
        await session.persist(issued, for: work, publishingMember: true, beforePublishing: beforePublishing)
    }

    private func token(
        for work: SessionWork,
        rejected: String?
    ) async throws(CancellationError) -> DomainResult<AccessToken> {
        let current: LoadedTokens
        switch await session.currentTokens(for: work) {
        case .success(let tokens): current = tokens
        case .failure(let error): return .failure(error)
        }
        let access = current.stored.accessToken
        let isStale = access == rejected || current.needsRefresh(clock: session.clock)
        let value = isStale ? await refresh(for: work, replacing: access) : .success(access)
        // 재발급은 다른 요청도 기다리므로 이 요청이 취소돼도 멈추지 않고, 끝난 뒤 이 요청만 취소로 끝냅니다.
        if Task.isCancelled { throw CancellationError() }
        return value.map { AccessToken(value: $0, generation: work.generation) }
    }

    private func refresh(for work: SessionWork, replacing stale: String) async -> DomainResult<String> {
        if let inFlight, inFlight.generation == work.generation {
            return await inFlight.task.value
        }
        let session = session
        // 기다리기 전에 진행 중 재발급을 기록해야 액터 재진입으로 들어온 요청이 같은 재발급을 기다립니다.
        let task = Task {
            let registered = await session.gate.start(work) {
                await session.rotate(for: work, replacing: stale)
            }
            return await registered?.value ?? .failure(.unauthorized)
        }
        inFlight = (work.generation, task)
        let value = await task.value
        if inFlight?.task == task {
            inFlight = nil
        }
        return value
    }
}

/// 재발급 액터가 쓰는 의존과 상태 없는 단계입니다. 재발급 작업은 액터 밖에서 돌아 다른 요청을 막지 않습니다.
private struct SessionTokens: Sendable {
    let gate: SessionGate
    let vault: SessionTokenVault
    let client: HTTPClient
    let clock: any AppClock

    /// `work`의 세대에 속한 토큰을 읽습니다. 세대 확인과 읽기를 같은 격리 안에서 해야
    /// 종료 뒤 새로 로그인한 회원의 토큰을 이전 세대의 요청에 붙이지 않습니다.
    func currentTokens(for work: SessionWork) async -> DomainResult<LoadedTokens> {
        let vault = vault
        switch await gate.commit(work, { vault.read() }) {
        case .some(.available(let tokens)):
            return .success(tokens)
        case .some(.corrupt):
            await gate.requestTermination(.reauthenticationRequired, for: work)
            return .failure(.unauthorized)
        case .some(.unreadable):
            // 읽기 실패는 일시적일 수 있어 세션을 끝내지 않고 이 요청만 실패시킵니다.
            return .failure(.unknown)
        case .some(.absent), .none:
            return .failure(.unauthorized)
        }
    }

    /// refresh 토큰을 한 번 회전합니다. 장벽이 닫힌 뒤 도착한 결과는 저장하지 않습니다.
    func rotate(for work: SessionWork, replacing stale: String) async -> DomainResult<String> {
        let current: LoadedTokens
        switch await currentTokens(for: work) {
        case .success(let tokens): current = tokens
        case .failure(let error): return .failure(error)
        }
        // 이 재발급을 기다리는 사이 다른 재발급이 이미 토큰을 바꿨으면 새 토큰을 그대로 씁니다.
        if current.stored.accessToken != stale, !current.needsRefresh(clock: clock) {
            return .success(current.stored.accessToken)
        }
        let response: DomainResult<IssuedTokens>
        do {
            response = try await client.send(
                HTTPRequest(.post, "auth/token/refresh", body: RefreshBody(refreshToken: current.stored.refreshToken)),
                decoding: IssuedTokens.self
            )
        } catch {
            // 장벽이 닫혀 취소됐으면 세션이 끝나는 중이고, 그 밖의 취소는 세션을 두고 이 요청만 실패시킵니다.
            return await gate.commit(work) { true } == nil ? .failure(.unauthorized) : .failure(.unknown)
        }
        switch response {
        case .success(let issued):
            switch await persist(issued, for: work, publishingMember: false) {
            case .stored:
                return .success(issued.accessToken)
            case .writeFailed:
                await gate.requestTermination(.tokenPersistenceFailed, for: work)
                return .failure(.unauthorized)
            case .sessionEnded:
                return .failure(.unauthorized)
            }
        case .failure(.unauthorized):
            await gate.requestTermination(.reauthenticationRequired, for: work)
            return .failure(.unauthorized)
        case .failure(.accountSuspended):
            await gate.requestTermination(.accountSuspended, for: work)
            return .failure(.unauthorized)
        case .failure(let error):
            // 연결 실패, 5xx와 응답 해석 실패는 세션을 유지하고 이 요청만 실패시킵니다.
            return .failure(error)
        }
    }

    /// 받은 토큰을 `work`의 세대가 아직 현재일 때만 저장합니다. 장벽이 닫힌 뒤 도착한 결과는 버립니다.
    func persist(
        _ issued: IssuedTokens,
        for work: SessionWork,
        publishingMember: Bool,
        beforePublishing: @escaping @Sendable () -> Void = {}
    ) async -> TokenPersistence {
        let vault = vault
        let receivedAt = clock.now()
        let receivedAtContinuous = clock.continuousNow()
        let stored = await gate.commitIsolated(work) { gate in
            let stored = vault.store(issued, receivedAt: receivedAt, receivedAtContinuous: receivedAtContinuous)
            if stored, publishingMember {
                beforePublishing()
                gate.publish(.member)
            }
            return stored
        }
        switch stored {
        case .none: return .sessionEnded
        case .some(true): return .stored
        case .some(false): return .writeFailed
        }
    }
}

/// 받은 토큰을 반영한 결과입니다.
enum TokenPersistence: Sendable, Equatable {
    case stored
    /// 저장하지 못했습니다. 호출자는 회원으로 공개하지 않습니다.
    case writeFailed
    /// 그 사이 종료가 시작돼 결과를 버렸습니다.
    case sessionEnded
}

private struct RefreshBody: Encodable, Sendable {
    let refreshToken: String
}
