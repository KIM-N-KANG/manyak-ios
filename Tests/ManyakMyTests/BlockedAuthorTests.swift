import Foundation
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakMy

/// 조회와 해제의 결과를 테스트가 정하는 대역입니다.
private final class FakeBlockedAuthors: BlockedAuthorAccess {
    let pages = PendingCalls<BlockedAuthorPage>()
    let unblocks = PendingCalls<Void>()
    private let received = Mutex<(cursors: [String?], ids: [String])>(([], []))

    var cursors: [String?] { received.withLock { $0.cursors } }
    var unblockedIds: [String] { received.withLock { $0.ids } }

    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<BlockedAuthorPage> {
        received.withLock { $0.cursors.append(cursor) }
        return try await pages.call()
    }

    func unblock(id: String) async throws(CancellationError) -> DomainResult<Void> {
        received.withLock { $0.ids.append(id) }
        return try await unblocks.call()
    }
}

@MainActor
@Suite("차단 목록 Store")
struct BlockedAuthorListStoreTests {
    private let api = FakeBlockedAuthors()

    private func page(_ ids: [String], next: String? = nil) -> BlockedAuthorPage {
        BlockedAuthorPage(
            items: ids.map { BlockedAuthor(id: $0, nickname: $0, profileImageURL: nil, blockedAt: nil) },
            nextCursor: next
        )
    }

    private func loadedStore(_ ids: [String], next: String? = nil) async -> BlockedAuthorListStore {
        let store = BlockedAuthorListStore(access: api)
        store.send(.appeared)
        #expect(await waitUntil { api.pages.resolve(.success(page(ids, next: next))) })
        #expect(await waitUntil { store.state.load == .loaded })
        return store
    }

    private func ids(_ store: BlockedAuthorListStore) -> [String] {
        store.state.authors.map(\.id)
    }

    @Test("첫 조회 실패와 빈 목록을 구분하고 다시 시도로 읽는다")
    func failureThenEmpty() async {
        let store = BlockedAuthorListStore(access: api)
        store.send(.appeared)
        #expect(await waitUntil { api.pages.resolve(.failure(.network)) })
        #expect(await waitUntil { store.state.load == .failed })
        #expect(!store.state.isEmpty)

        store.send(.retry)
        #expect(await waitUntil { store.state.load == .loading && api.pages.waitingCount == 1 })
        api.pages.resolve(.success(page([])))
        #expect(await waitUntil { store.state.isEmpty })
    }

    @Test("다음 페이지는 중복 없이 잇고, 실패하면 항목을 둔 채 다시 시도로만 읽는다")
    func paging() async {
        let store = await loadedStore(["a", "b"], next: "c1")
        store.send(.reachEnd)
        store.send(.reachEnd)
        #expect(await waitUntil { api.pages.resolve(.failure(.network)) })
        #expect(await waitUntil { store.state.loadMoreFailed })
        store.send(.reachEnd)
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(ids(store) == ["a", "b"])
        #expect(api.cursors == [nil, "c1"])

        store.send(.retryMore)
        #expect(await waitUntil { api.pages.resolve(.success(page(["b", "c"]))) })
        #expect(await waitUntil { ids(store) == ["a", "b", "c"] })
        #expect(api.cursors == [nil, "c1", "c1"])
    }

    @Test("해제는 항목마다 한 번만 보내고 성공한 항목만 뺀다")
    func unblocks() async {
        let store = await loadedStore(["a", "b"])
        let effects = CollectedEffects(store.effects())
        store.send(.unblock(id: "a"))
        store.send(.unblock(id: "a"))
        #expect(await waitUntil { store.state.unblocking == ["a"] && api.unblocks.waitingCount == 1 })
        store.send(.unblock(id: "b"))
        #expect(await waitUntil { api.unblocks.waitingCount == 2 })

        api.unblocks.resolve(.success(()))
        #expect(await waitUntil { ids(store) == ["b"] })
        api.unblocks.resolve(.failure(.network))
        #expect(await waitUntil { store.state.unblocking.isEmpty })
        #expect(ids(store) == ["b"])
        #expect(api.unblockedIds == ["a", "b"])
        #expect(await waitUntil { effects.received == [.unblocked, .unblockFailed] })
    }

    @Test("해제 전에 만들어진 응답이 늦게 와도 해제한 항목을 되살리지 않는다")
    func staleResponse() async {
        let store = await loadedStore(["a", "b"])
        store.send(.appeared)
        #expect(await waitUntil { api.pages.waitingCount == 1 })
        #expect(ids(store) == ["a", "b"])
        store.send(.unblock(id: "a"))
        #expect(await waitUntil { api.unblocks.resolve(.success(())) })
        #expect(await waitUntil { ids(store) == ["b"] })

        api.pages.resolve(.success(page(["a", "b"])))
        #expect(await waitUntil { store.state.finishedLoads == 2 })
        #expect(ids(store) == ["b"])
    }

    @Test("읽은 항목을 모두 해제해도 다음 페이지가 있으면 빈 목록이 아니고 이어 읽는다")
    func unblockingEverythingLoaded() async {
        let store = await loadedStore(["a"], next: "c1")
        store.send(.unblock(id: "a"))
        #expect(await waitUntil { api.unblocks.resolve(.success(())) })
        #expect(await waitUntil { store.state.authors.isEmpty })
        #expect(!store.state.isEmpty)

        store.send(.reachEnd)
        #expect(await waitUntil { api.pages.resolve(.success(page(["b"]))) })
        #expect(await waitUntil { ids(store) == ["b"] })
    }

    @Test("다시 들어와 읽다 실패하면 보던 목록을 둔다")
    func reloadFailureKeepsList() async {
        let store = await loadedStore(["a"])
        store.send(.appeared)
        #expect(await waitUntil { api.pages.resolve(.failure(.network)) })
        #expect(await waitUntil { store.state.finishedLoads == 2 })
        #expect(store.state.load == .loaded)
        #expect(ids(store) == ["a"])
    }

    @Test("빈 목록을 다시 읽다 실패하면 빈 목록이 아니라 실패를 보인다")
    func reloadFailureOnEmptyList() async {
        let store = await loadedStore([])
        store.send(.appeared)
        #expect(await waitUntil { api.pages.resolve(.failure(.network)) })
        #expect(await waitUntil { store.state.load == .failed })
        #expect(!store.state.isEmpty)
    }

    @Test("다음 페이지를 읽는 중에 다시 들어오면 그 조회를 취소하고 첫 페이지로 바꾼다")
    func reappearDuringLoadMore() async {
        let store = await loadedStore(["a"], next: "c1")
        store.send(.reachEnd)
        #expect(await waitUntil { store.state.isLoadingMore && api.pages.waitingCount == 1 })
        store.send(.appeared)
        #expect(await waitUntil { api.cursors == [nil, "c1", nil] && api.pages.waitingCount == 1 })
        #expect(!store.state.isLoadingMore)

        api.pages.resolve(.success(page(["b"], next: "c2")))
        #expect(await waitUntil { ids(store) == ["b"] })
        #expect(store.state.canLoadMore)
    }

    @Test("다음 페이지를 읽는 중에 해제한 항목은 늦은 응답에 있어도 붙이지 않는다")
    func unblockDuringLoadMore() async {
        let store = await loadedStore(["a", "b"], next: "c1")
        store.send(.reachEnd)
        #expect(await waitUntil { api.pages.waitingCount == 1 })
        store.send(.unblock(id: "a"))
        #expect(await waitUntil { api.unblocks.resolve(.success(())) })
        #expect(await waitUntil { ids(store) == ["b"] })
        api.pages.resolve(.success(page(["a", "c"])))
        #expect(await waitUntil { ids(store) == ["b", "c"] })
    }
}

@MainActor
@Suite("차단 목록 요청")
struct BlockedAuthorAPITests {
    @Test("커서를 그대로 보내고 항목과 다음 커서를 받는다")
    func page() async throws {
        let stub = HTTPStub { _ in
            .json(
                #"{"items":[{"blockId":"b1","nickname":"작가","profileImageUrl":"https://cdn.manyak.app/a.png","#
                    + #""blockedAt":"2026-12-22T16:00:00Z"},"#
                    + #"{"blockId":"b2","nickname":"별","profileImageUrl":null,"blockedAt":"2026-12-21T00:00:00Z"}],"#
                    + #""nextCursor":"n2"}"#
            )
        }
        let api = BlockedAuthorAPI(client: makeAuthorizedClient(stub), requests: AuthorBlockRequests())

        let first = try await api.page(after: nil).get()
        _ = try await api.page(after: "n2")

        #expect(first.items.map(\.id) == ["b1", "b2"])
        #expect(first.items[0].profileImageURL?.absoluteString == "https://cdn.manyak.app/a.png")
        #expect(first.items[0].blockedAt.map(SeoulDate.dayString(from:)) == "2026-12-23")
        #expect(first.items[1].profileImageURL == nil)
        #expect(first.nextCursor == "n2")
        #expect(
            stub.requests.compactMap { $0.url?.absoluteString } == [
                "https://dev-api.manyak.app/api/v1/users/me/blocks",
                "https://dev-api.manyak.app/api/v1/users/me/blocks?cursor=n2",
            ]
        )
    }

    @Test("첫 페이지는 진행 중인 해제가 끝난 뒤에 조회한다")
    func firstPageWaitsForUnblock() async throws {
        let stub = HTTPStub { _ in .json(#"{"items":[],"nextCursor":null}"#) }
        let requests = AuthorBlockRequests()
        let running = PendingCalls<Void>()
        let api = BlockedAuthorAPI(client: makeAuthorizedClient(stub), requests: requests)
        let unblock = Task {
            _ = try? await requests.run { () async throws(CancellationError) in try await running.call() }
        }
        #expect(await waitUntil { running.waitingCount == 1 })

        let page = Task { try await api.page(after: nil).get() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.requests.isEmpty)

        running.resolve(.success(()))
        #expect(try await page.value.items.isEmpty)
        #expect(stub.requests.count == 1)
        await unblock.value
    }

    @Test("DELETE로 해제하고 204를 성공으로 받아 목록에 알린다")
    func unblock() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let changes = AuthorBlockChanges()
        let stream = changes.changes()
        let api = BlockedAuthorAPI(client: makeAuthorizedClient(stub), requests: AuthorBlockRequests(changes: changes))

        let result = try await api.unblock(id: "b1")

        #expect(throws: Never.self) { try result.get() }
        #expect(stub.requests.first?.httpMethod == "DELETE")
        #expect(stub.requests.first?.url?.path() == "/api/v1/users/me/blocks/b1")
        var signals = stream.makeAsyncIterator()
        #expect(await signals.next() != nil)
    }
}
