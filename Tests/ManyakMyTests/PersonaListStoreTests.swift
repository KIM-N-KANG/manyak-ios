import ManyakCommon
import ManyakNavigation
import ManyakTesting
import Testing

@testable import ManyakMy

@MainActor
@Suite("페르소나 관리 목록 Store")
struct PersonaListStoreTests {
    private let analytics = AnalyticsLog()

    private func makeStore(_ personas: FakePersonas) -> (PersonaListStore, CollectedEffects<PersonaListEffect>) {
        let store = PersonaListStore(source: personas, analytics: analytics)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("들어오면 목록을 다시 읽고 받은 목록을 응답 순서대로 보인다")
    func loadsOnAppear() async {
        let personas = FakePersonas(personas: nil)
        personas.refreshResult = .success([persona(2), persona(1)])
        let (store, _) = makeStore(personas)

        #expect(await waitUntil { store.state.content == .list([persona(2), persona(1)]) })
        #expect(personas.refreshCount == 1)
        #expect(analytics.names == ["client_personaList_viewed"])
    }

    @Test("받아 둔 목록이 없을 때 실패하면 실패 자리를 두고 다시 시도가 다시 읽는다")
    func failureShowsRetry() async {
        let personas = FakePersonas(personas: nil)
        personas.refreshResult = .failure(.network)
        let (store, _) = makeStore(personas)
        #expect(await waitUntil { store.state.content == .failed })

        personas.refreshResult = .success([])
        store.send(.retry)
        #expect(await waitUntil { store.state.content == .empty })
    }

    @Test("10개면 추가가 상한 안내를 보이고 그보다 적으면 생성 화면을 연다")
    func addRespectsLimit() async {
        let full = FakePersonas(personas: (1...Persona.maxCount).map { persona($0) })
        let (fullStore, fullEffects) = makeStore(full)
        #expect(await waitUntil { full.refreshCount == 1 })
        fullStore.send(.add)
        #expect(await waitUntil { fullEffects.received == [.limitReached] })

        let some = FakePersonas(personas: [persona(1)])
        let (store, effects) = makeStore(some)
        store.send(.add)
        #expect(await waitUntil { effects.received == [.open(.personaCreate(originStoryId: nil))] })
    }

    @Test("삭제하기는 확인창을 띄우고 확인하면 지우고 알린다")
    func deletesAfterConfirm() async {
        let personas = FakePersonas(personas: [persona(1), persona(2)])
        let (store, effects) = makeStore(personas)

        store.send(.requestDelete(persona(1)))
        store.send(.confirmDelete(persona(1)))

        #expect(await waitUntil { effects.received == [.deleted] && store.state.deleteTarget == nil })
        #expect(personas.deleted == ["p1"])
        #expect(!store.state.isDeleting)
        #expect(analytics.names.last == "client_personaList_persona_deleted")
    }

    @Test("삭제 요청 중에는 다른 페르소나의 수정하기와 삭제하기를 받지 않는다")
    func ignoresEditAndDeleteWhileDeleting() async {
        let personas = FakePersonas(personas: [persona(1), persona(2)])
        let pending = PendingCalls<Void>()
        personas.pendingDeletes = pending
        let (store, effects) = makeStore(personas)

        store.send(.requestDelete(persona(1)))
        store.send(.confirmDelete(persona(1)))
        #expect(await waitUntil { pending.waitingCount == 1 && store.state.isDeleting })
        let refreshes = personas.refreshCount
        store.send(.edit(persona(2)))
        store.send(.requestDelete(persona(2)))
        // Intent는 순서대로 처리되므로 뒤에 보낸 다시 읽기가 시작되면 앞 조작도 처리가 끝났습니다.
        store.send(.retry)
        #expect(await waitUntil { personas.refreshCount > refreshes })
        #expect(store.state.deleteTarget == persona(1))
        pending.resolve(.success(()))

        #expect(await waitUntil { effects.received == [.deleted] && !store.state.isDeleting })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.deleteTarget == nil)
        #expect(personas.deleted == ["p1"])
    }

    @Test("삭제가 실패하면 확인창을 닫고 실패를 알린다")
    func deleteFailure() async {
        let personas = FakePersonas(personas: [persona(1)])
        personas.deleteResult = .failure(.network)
        let (store, effects) = makeStore(personas)

        store.send(.requestDelete(persona(1)))
        store.send(.confirmDelete(persona(1)))

        #expect(await waitUntil { effects.received == [.deleteFailed] && store.state.deleteTarget == nil })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.content == .list([persona(1)]))
    }

    @Test("확인창이 닫히며 보낸 취소가 삭제하기보다 먼저 와도 그 항목을 지운다")
    func cancelBeforeConfirmStillDeletes() async {
        let personas = FakePersonas(personas: [persona(1)])
        let (store, effects) = makeStore(personas)
        store.send(.requestDelete(persona(1)))
        #expect(await waitUntil { store.state.deleteTarget == persona(1) })

        store.send(.cancelDelete)
        store.send(.confirmDelete(persona(1)))

        #expect(await waitUntil { effects.received == [.deleted] })
        #expect(personas.deleted == ["p1"])
    }
}
