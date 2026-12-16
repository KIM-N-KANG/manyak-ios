import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

final class FakeFeedback: FeedbackSending {
    struct Sent: Equatable {
        let body: String
        let email: String?
    }

    let results = AsyncGate<DomainResult<Void>>()
    private let recorded = Mutex<[Sent]>([])
    var sent: [Sent] { recorded.withLock { $0 } }

    func send(body: String, email: String?) async throws(CancellationError) -> DomainResult<Void> {
        recorded.withLock { $0.append(Sent(body: body, email: email)) }
        return await results.wait()
    }
}

@MainActor
@Suite("피드백 Store")
struct FeedbackStoreTests {
    private let api = FakeFeedback()
    private let analytics = AnalyticsLog()

    private func makeStore() -> (FeedbackStore, CollectedEffects<FeedbackEffect>) {
        let store = FeedbackStore(sender: api, analytics: analytics)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("빈 본문과 형식이 틀린 이메일은 보내지 않고 칸마다 오류를 둔다")
    func validates() async {
        let (store, _) = makeStore()
        store.send(.bodyChanged("   "))
        store.send(.emailChanged("not-mail"))
        store.send(.submit)

        #expect(await waitUntil { store.state.errors == FeedbackErrors(body: true, email: true) })
        #expect(api.sent.isEmpty)
        store.send(.bodyChanged("    "))
        store.send(.emailChanged(""))
        #expect(await waitUntil { !store.state.errors.email })
        #expect(store.state.errors.body)
        store.send(.bodyChanged("내용"))
        #expect(await waitUntil { !store.state.errors.body })
        #expect(await waitUntil { !store.state.errors.email })
    }

    @Test("입력하고 곧바로 보내도 앞뒤 공백을 뺀 마지막 입력을 보내고 성공하면 비운 뒤 감사 안내를 낸다")
    func submitsLatestInput() async {
        let (store, effects) = makeStore()
        store.send(.bodyChanged(" 불편"))
        store.send(.bodyChanged(" 불편했어요 "))
        store.send(.emailChanged(" me@manyak.app "))
        store.send(.submit)
        #expect(await waitUntil { api.results.waitingCount == 1 && store.state.isSubmitting })
        #expect(api.sent == [FakeFeedback.Sent(body: "불편했어요", email: "me@manyak.app")])

        api.results.finish(.success(()))
        #expect(await waitUntil { effects.received == [.submitted] && store.state == FeedbackState() })
        #expect(analytics.names == ["client_feedback_viewed", "client_feedback_form_submitted"])
    }

    @Test("실패하면 입력을 두고 알린다")
    func failureKeepsInput() async {
        let (store, effects) = makeStore()
        store.send(.bodyChanged("내용"))
        store.send(.submit)
        #expect(await waitUntil { api.results.waitingCount == 1 })
        #expect(api.sent.first?.email == nil)
        api.results.finish(.failure(.network))

        #expect(await waitUntil { effects.received == [.failed] && !store.state.isSubmitting })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.body == "내용")
    }

    @Test("본문은 UTF-16 500 단위에서 글자를 쪼개지 않고 멈추고 제출 중에는 입력을 바꾸지 않는다")
    func limitsAndLocks() {
        #expect(FeedbackStore.limitedBody(String(repeating: "😀", count: 300)).utf16.count == 500)
        var state = FeedbackState()
        state.isSubmitting = true
        #expect(FeedbackStore.reduce(state, .bodyChanged("x")) == state)
    }
}

@Suite("피드백 요청")
struct FeedbackAPITests {
    @Test("게스트와 회원 모두 본문, 플랫폼 IOS와 마케팅 버전을 보내고 이메일이 없으면 키를 뺀다", arguments: [true, false])
    func sendsPlatformAndVersion(isGuest: Bool) async throws {
        let stub = HTTPStub { _ in HTTPStub.Response(status: 201) }
        let api = FeedbackAPI(client: makeOptionalAuthClient(stub, isGuest: isGuest), appVersion: "1.0.0")

        try await api.send(body: "내용", email: nil).get()

        let request = try #require(stub.requests.first)
        #expect(request.url?.path() == "/api/v1/feedbacks")
        #expect((request.value(forHTTPHeaderField: "Authorization") == nil) == isGuest)
        let body = try #require(request.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json == ["body": "내용", "platform": "IOS", "appVersion": "1.0.0"])
    }
}
