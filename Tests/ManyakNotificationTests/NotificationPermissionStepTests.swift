import ManyakTesting
import Testing

@testable import ManyakNotification

@MainActor
struct NotificationPermissionStepTests {
    @Test("미결정이면 한 번 요청하고 답한 뒤 단계를 끝낸다")
    func requestsOnceWhenNotDetermined() async {
        let authorizer = FakeAuthorizer(.notDetermined)
        let step = NotificationPermissionStep(authorizer: authorizer)

        await step.run()
        await step.run()

        #expect(step.isSettled)
        #expect(authorizer.requests == 1)
    }

    @Test("이미 답했으면 요청 없이 끝낸다", arguments: [NotificationAuthorization.denied, .authorized])
    func skipsRequestWhenAnswered(_ status: NotificationAuthorization) async {
        let authorizer = FakeAuthorizer(status)
        let step = NotificationPermissionStep(authorizer: authorizer)

        await step.run()

        #expect(step.isSettled)
        #expect(authorizer.requests == 0)
    }

    @Test("요청 창에 답하기 전에는 단계가 끝나지 않는다")
    func staysUnsettledUntilAnswered() async {
        let authorizer = FakeAuthorizer(.notDetermined, holdsRequest: true)
        let step = NotificationPermissionStep(authorizer: authorizer)

        let running = Task { await step.run() }
        #expect(await waitUntil { authorizer.requests == 1 })
        #expect(!step.isSettled)

        authorizer.answer()
        await running.value
        #expect(step.isSettled)
    }
}

@MainActor
private final class FakeAuthorizer: NotificationAuthorizing {
    private let status: NotificationAuthorization
    private let holdsRequest: Bool
    private var waiting: CheckedContinuation<Void, Never>?
    private(set) var requests = 0

    init(_ status: NotificationAuthorization, holdsRequest: Bool = false) {
        self.status = status
        self.holdsRequest = holdsRequest
    }

    func authorization() -> NotificationAuthorization {
        status
    }

    func requestAuthorization() async -> Bool {
        requests += 1
        if holdsRequest {
            await withCheckedContinuation { waiting = $0 }
        }
        return true
    }

    func answer() {
        waiting?.resume()
        waiting = nil
    }
}
