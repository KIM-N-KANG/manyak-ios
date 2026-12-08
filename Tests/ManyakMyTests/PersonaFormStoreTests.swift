import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakMy

@MainActor
@Suite("페르소나 폼 Store")
struct PersonaFormStoreTests {
    private let analytics = AnalyticsLog()

    private func makeStore(
        _ mode: PersonaFormMode,
        personas: FakePersonas
    ) -> (PersonaFormStore, CollectedEffects<PersonaFormEffect>) {
        let store = PersonaFormStore(mode: mode, source: personas, analytics: analytics)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("빈 칸으로 저장하면 칸마다 오류를 두고 고친 칸의 오류만 푼다")
    func validatesRequiredFields() async {
        let personas = FakePersonas(personas: [])
        let (store, _) = makeStore(.create(originStoryId: nil), personas: personas)

        store.send(.nameChanged("   "))
        store.send(.submit)
        #expect(await waitUntil { store.state.errors == PersonaFormErrors(name: true, gender: true, feature: true) })

        store.send(.genderSelected(.male))
        #expect(await waitUntil { !store.state.errors.gender })
        #expect(store.state.errors.name)
        #expect(store.state.errors.feature)
        #expect(personas.created.isEmpty)
    }

    @Test("이름은 줄바꿈과 탭을 공백으로 바꾸고 20자에서, 특징은 500자에서 멈춘다")
    func limitsInput() async {
        let (store, _) = makeStore(.create(originStoryId: nil), personas: FakePersonas(personas: []))

        store.send(.nameChanged("가\n나\t" + String(repeating: "다", count: 30)))
        store.send(.featureChanged(String(repeating: "라", count: 600)))

        #expect(await waitUntil { store.state.feature.count == 500 })
        #expect(store.state.name.hasPrefix("가 나 "))
        #expect(store.state.name.count == 20)
    }

    @Test("입력하고 곧바로 저장해도 마지막 입력을 소개 글로 합쳐 보내고 저장하면 알린 뒤 닫는다")
    func submitsLatestInput() async {
        let personas = FakePersonas(personas: [])
        personas.saveResult = .success(persona(1))
        let (store, effects) = makeStore(.create(originStoryId: "story-1"), personas: personas)

        store.send(.nameChanged(" 윤해솔 "))
        store.send(.genderSelected(.female))
        store.send(.featureChanged("## 성격\n겁이 많다 "))
        store.send(.submit)

        #expect(await waitUntil { effects.received == [.saved] })
        #expect(personas.created.count == 1)
        #expect(personas.created.first?.name == "윤해솔")
        #expect(personas.created.first?.description == "# 주인공\n## 성별\n여성\n## 성격\n겁이 많다")
        #expect(personas.created.first?.originStoryId == "story-1")
        #expect(
            analytics.names == [
                "client_personaCreate_viewed", "client_personaCreate_form_submitted", "client_personaCreate_completed",
            ]
        )
    }

    @Test("만들기가 10개 상한으로 거절되면 상한 안내를 보이고 입력을 둔다")
    func createLimitReached() async {
        let personas = FakePersonas(personas: [])
        personas.saveResult = .failure(.server(status: 409, code: "CONFLICT", requestId: nil))
        let (store, effects) = makeStore(.create(originStoryId: nil), personas: personas)
        store.send(.nameChanged("이름"))
        store.send(.genderSelected(.male))
        store.send(.featureChanged("특징"))
        store.send(.submit)

        #expect(await waitUntil { effects.received == [.limitReached] && !store.state.isSubmitting })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.name == "이름")
    }

    @Test("수정은 목록의 항목으로 칸을 채우고 저장 실패는 입력을 둔 채 알린다")
    func editFillsAndKeepsInputOnFailure() async {
        let personas = FakePersonas(personas: [persona(1, description: "# 주인공\n## 성별\n남성\n## 말투\n존댓말")])
        let (store, effects) = makeStore(.edit(personaId: "p1"), personas: personas)

        #expect(await waitUntil { store.state.load == .ready })
        #expect(store.state.name == "이름1")
        #expect(store.state.gender == .male)
        #expect(store.state.feature == "## 말투\n존댓말")

        store.send(.featureChanged("반말"))
        store.send(.submit)
        #expect(await waitUntil { effects.received == [.saveFailed] && !store.state.isSubmitting })
        #expect(personas.updated.first?.description == "# 주인공\n## 성별\n남성\n반말")
        #expect(store.state.feature == "반말")
    }

    @Test("목록에 없는 수정 대상은 다시 읽고 그래도 없으면 찾을 수 없다고 보인다")
    func editMissingPersona() async {
        let personas = FakePersonas(personas: nil)
        personas.refreshResult = .success([persona(2)])
        let (store, _) = makeStore(.edit(personaId: "p1"), personas: personas)

        #expect(await waitUntil { store.state.load == .notFound })
        #expect(personas.refreshCount == 1)
    }

    @Test("저장 중에는 입력을 바꾸지 않는다")
    func submittingLocksInput() {
        var state = PersonaFormState(mode: .create(originStoryId: nil), load: .ready)
        state.name = "이름"
        state.isSubmitting = true

        for event in [PersonaFormEvent.nameChanged("다른"), .genderSelected(.female), .featureChanged("특징")] {
            #expect(PersonaFormStore.reduce(state, event) == state)
        }
    }

    @Test("상한과 카운터는 서버처럼 UTF-16 단위로 세고 글자를 쪼개지 않는다")
    func limitsByUTF16() {
        let family = "👨‍👩‍👧"
        #expect(family.utf16.count == 8)
        let name = PersonaFormStore.limitedName(String(repeating: family, count: 3))
        #expect(name == family + family)
        #expect(PersonaFormStore.limitedFeature(String(repeating: "😀", count: 300)).utf16.count == 500)
    }

    @Test("수정 화면은 상한보다 긴 기존 값을 자르지 않고 채운다")
    func fillKeepsLongExistingValues() {
        let feature = String(repeating: "가", count: 700)
        let state = PersonaFormStore.reduce(
            PersonaFormState(mode: .edit(personaId: "p1"), load: .loading),
            .filled(Persona(id: "p1", name: String(repeating: "나", count: 25), description: feature))
        )
        #expect(state.feature == feature)
        #expect(state.name.count == 25)
    }
}
