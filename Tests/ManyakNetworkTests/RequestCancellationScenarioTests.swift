import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

/// 시나리오 CLIENT-IOS-03 가운데 요청 취소와 single-flight를 Store와 요청 계층을 이어 확인합니다.
@MainActor
@Suite("요청 취소와 single-flight")
struct RequestCancellationScenarioTests {
    @Test("같은 조회 Intent가 겹치면 요청을 한 번만 보낸다")
    func singleFlightSendsOnce() async throws {
        let release = Flag()
        let stub = HTTPStub { _ in
            while !release.isSet { try await Task.sleep(for: .milliseconds(5)) }
            return .json(#"{"id":"a","createdAt":"2026-11-29T01:02:03Z"}"#)
        }
        let store = ItemStore(client: makeClient(stub))

        store.send(.load)
        store.send(.load)
        #expect(await waitUntil { stub.requests.count == 1 })
        store.send(.load)
        release.set()

        #expect(await waitUntil { store.state.loaded == ["a"] })
        #expect(stub.requests.count == 1)
    }

    @Test("요청 중 작업을 취소하면 전송이 취소되고 실패 Event와 오류 표시가 없다")
    func cancelReportsNothing() async throws {
        let handlerCancelled = Flag()
        let stub = HTTPStub { _ in
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                handlerCancelled.set()
                throw error
            }
            return .init(status: 204)
        }
        let store = ItemStore(client: makeClient(stub))

        store.send(.load)
        #expect(await waitUntil { stub.requests.count == 1 })
        store.send(.stop)

        #expect(await waitUntil { handlerCancelled.isSet })
        store.send(.ping)
        #expect(await waitUntil { store.state.pings == 1 })
        #expect(store.state.failures.isEmpty)
        #expect(store.state.loaded.isEmpty)
    }

    @Test("Store가 해제되면 진행 중인 요청도 취소된다")
    func releasingStoreCancelsRequest() async throws {
        let handlerCancelled = Flag()
        let stub = HTTPStub { _ in
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                handlerCancelled.set()
                throw error
            }
            return .init(status: 204)
        }
        var store: ItemStore? = ItemStore(client: makeClient(stub))

        store?.send(.load)
        #expect(await waitUntil { stub.requests.count == 1 })
        store = nil

        #expect(await waitUntil { handlerCancelled.isSet })
    }
}

private final class ItemStore: MviStore<ItemStore.Intent, ItemStore.Event, ItemStore.State, Never> {
    enum Intent: Sendable {
        case load
        case stop
        case ping
    }

    enum Event: Sendable {
        case loaded(String)
        case failed(DomainError)
        case pinged
    }

    struct State {
        var loaded: [String] = []
        var failures: [DomainError] = []
        var pings = 0
    }

    private let client: HTTPClient

    init(client: HTTPClient) {
        self.client = client
        super.init(initialState: State())
    }

    override func handle(_ intent: Intent) async {
        switch intent {
        case .load:
            launch("load", policy: .singleFlight) { [client] output throws(CancellationError) in
                switch try await client.send(HTTPRequest(.get, "items/a"), decoding: Item.self) {
                case .success(let item): await output.send(.loaded(item.id))
                case .failure(let error): await output.send(.failed(error))
                }
            }
        case .stop:
            cancel("load")
        case .ping:
            dispatch(.pinged)
        }
    }

    override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
        var next = state
        switch event {
        case .loaded(let id): next.loaded.append(id)
        case .failed(let error): next.failures.append(error)
        case .pinged: next.pings += 1
        }
        return next
    }
}
