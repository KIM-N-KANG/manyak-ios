import ManyakAuth
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakLegal

/// 기존 회원의 재동의입니다. 로그인한 회원의 회원 동의와 기존 회원이 로그인해 받는 가입 대기 둘 다 재동의입니다.
///
/// 루트는 `marketingAnswer`가 있을 때만 알림 저장 경로에 넘기고, 그 경로는 거절이면 기기에 첫 거절을, 허용이면 서버 광고
/// 동의를 저장합니다. 재동의 뒤 답이 비어 있으면 광고 질문 기록과 서버 광고 동의가 바뀌지 않습니다.
@MainActor
@Suite("재동의")
struct ReconsentTests {
    private let records = FakeRecords()
    private let signups = FakeSignups()
    private let session = Feed<SessionState>(.pending)
    private static let terms = [RequiredConsent(item: .terms, version: "v1.5")]

    private func makeStore() -> ConsentStore {
        let session = session
        let store = ConsentStore(
            records: records,
            signups: signups,
            sessionStates: { session.values },
            signOut: {}
        )
        store.send(.started)
        return store
    }

    @Test("로그인한 회원의 재동의는 광고성 알림을 묻지 않고 기록한 뒤에도 선택 항목의 답을 남기지 않는다")
    func memberRecordLeavesNoAnswer() async {
        let store = makeStore()
        session.send(.guest(notice: nil))
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: Self.terms)))
        #expect(await waitUntil { store.state.isSheetPresented })
        #expect(store.state.isReconsent)
        #expect(!store.state.asksMarketing)

        store.send(.toggleMarketing)
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })
        #expect(store.state.checked == [.terms])
        #expect(!store.state.marketingOptIn)
        store.send(.submit)
        #expect(await waitUntil { records.records.waitingCount == 1 })
        #expect(records.records.requests == [Self.terms])
        records.records.finish(.success(ConsentStatus(required: [])))

        #expect(await waitUntil { store.state.isSatisfied })
        #expect(!store.state.isSheetPresented)
        #expect(store.state.marketingAnswer == nil)
    }

    @Test("기존 회원이 로그인해 가입 대기로 재동의하면 광고성 알림을 묻지 않고 완료 뒤에도 답을 남기지 않는다")
    func existingMemberSignupLeavesNoAnswer() async {
        let store = makeStore()
        session.send(.guest(notice: nil))
        signups.publish(PendingSignup(required: Self.terms, isExistingMember: true))
        #expect(await waitUntil { store.state.isSheetPresented })
        #expect(store.state.isReconsent)
        #expect(!store.state.asksMarketing)

        store.send(.toggleAll)
        store.send(.toggleMarketing)
        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 && store.state.isLocked })
        #expect(signups.completions.requests == [Self.terms])
        #expect(!store.state.marketingOptIn)

        session.send(.member)
        signups.publish(nil)
        signups.completions.finish(.success(()))
        #expect(await waitUntil { records.fetches.waitingCount == 1 && store.state.target == .member(.signedIn) })
        records.fetches.finish(.success(ConsentStatus(required: [])))

        #expect(await waitUntil { store.state.isSatisfied && !store.state.isSubmitting })
        #expect(store.state.marketingAnswer == nil)
    }

    @Test("신규 가입만 광고성 알림을 묻고 가입의 답은 이어진 회원 재동의가 덮지 않는다")
    func signupAnswerSurvivesMemberRecord() {
        let signup = ConsentStore.reduce(ConsentState(), .signupRequired(PendingSignup(required: Self.terms)))
        #expect(!signup.isReconsent)
        #expect(signup.asksMarketing)

        var member = ConsentStore.reduce(signup, .signupCompleted(marketingAnswer: true))
        member = ConsentStore.reduce(member, .checkStarted(.signedIn))
        member = ConsentStore.reduce(member, .loaded(required: [RequiredConsent(item: .privacy, version: "v1.9")]))
        #expect(member.isReconsent)
        member = ConsentStore.reduce(member, .satisfied)

        #expect(member.isSatisfied)
        #expect(member.marketingAnswer == true)
    }
}
