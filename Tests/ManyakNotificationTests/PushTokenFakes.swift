import Foundation
import ManyakCommon
import Synchronization

@testable import ManyakNotification

final class FakePushTokens: PushTokenProviding {
    private struct State {
        var token: String?
        var deletes = 0
        var deleteResult = true
        var updates: [AsyncStream<String>.Continuation] = []
    }

    private let state: Mutex<State>

    init(token: String?) {
        state = Mutex(State(token: token))
    }

    var deletes: Int {
        state.withLock { $0.deletes }
    }

    func setDeleteResult(_ result: Bool) {
        state.withLock { $0.deleteResult = result }
    }

    /// 토큰을 바꾸고 갱신을 알립니다.
    func refresh(to token: String) {
        let targets = state.withLock { state in
            state.token = token
            return state.updates
        }
        for continuation in targets {
            continuation.yield(token)
        }
    }

    func setAPNsToken(_ token: Data) async {}

    func currentToken() async -> String? {
        state.withLock { $0.token }
    }

    func tokenUpdates() -> AsyncStream<String> {
        let (stream, continuation) = AsyncStream.makeStream(of: String.self)
        state.withLock { $0.updates.append(continuation) }
        return stream
    }

    func deleteToken() async -> Bool {
        state.withLock { state in
            state.deletes += 1
            return state.deleteResult
        }
    }
}

final class FakePushTokenRequests: PushTokenRequesting {
    private struct State {
        var registered: [String] = []
        var deleted: [String] = []
        var registerResult: DomainResult<Void> = .success(())
        var holdsDelete = false
        var holdsRegister = false
    }

    private let state = Mutex(State())

    var registered: [String] {
        state.withLock { $0.registered }
    }

    var deleted: [String] {
        state.withLock { $0.deleted }
    }

    func setRegisterResult(_ result: DomainResult<Void>) {
        state.withLock { $0.registerResult = result }
    }

    /// 삭제 요청이 응답하지 않는 경우입니다.
    func holdDeletes() {
        state.withLock { $0.holdsDelete = true }
    }

    /// 등록 응답을 풀 때까지 붙잡습니다. 취소돼도 응답을 돌려줘 늦게 도착한 응답을 흉내 냅니다.
    func holdRegisters() {
        state.withLock { $0.holdsRegister = true }
    }

    func releaseRegisters() {
        state.withLock { $0.holdsRegister = false }
    }

    func register(_ token: String) async throws(CancellationError) -> DomainResult<Void> {
        let result = state.withLock { state in
            state.registered.append(token)
            return state.registerResult
        }
        while state.withLock({ $0.holdsRegister }) {
            try? await Task.sleep(for: .milliseconds(1))
        }
        return result
    }

    func delete(_ token: String) async throws(CancellationError) -> DomainResult<Void> {
        let holds = state.withLock { state in
            state.deleted.append(token)
            return state.holdsDelete
        }
        if holds {
            while !Task.isCancelled {
                await Task.yield()
            }
        }
        return .success(())
    }
}

final class FakeDeliveredNotifications: DeliveredNotificationClearing {
    private let count = Mutex(0)

    var removals: Int {
        count.withLock { $0 }
    }

    func removeAll() async {
        count.withLock { $0 += 1 }
    }
}

func makeDeletionRecord() -> DeviceTokenDeletionRecord {
    let suite = "test.notification.\(UUID().uuidString)"
    return DeviceTokenDeletionRecord(defaults: UserDefaults(suiteName: suite) ?? UserDefaults())
}
