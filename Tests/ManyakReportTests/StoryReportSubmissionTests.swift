import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakReport

@MainActor
@Suite("신고 제출과 앱 수명 제출기")
struct StoryReportSubmissionTests {
    private let submittedToast = "신고가 접수되었어요"
    private let failedToast = "신고를 접수하지 못했어요"

    /// 시트를 열고 사유와 상세를 넣은 뒤 제출해 요청이 서버에 닿을 때까지 기다립니다.
    private func submit(
        _ store: ReportingStore,
        _ harness: ReportHarness,
        detail: String = "상세",
        expectedRequests: Int = 1
    ) async {
        store.send(.report(.open(storyId: "story-1")))
        store.send(.report(.selectReason(.spam)))
        store.send(.report(.changeDetail(detail)))
        #expect(await waitUntil { store.state.report.canSubmit })
        store.send(.report(.submit))
        #expect(await waitUntil { harness.stub.requests.count == expectedRequests })
    }

    @Test("대상이 없으면 열지 않고 열 때 대상과 진입 화면을 분석에 싣는다")
    func opensWithTarget() async {
        let harness = ReportHarness { _ in .init(status: 201) }
        let store = harness.makeStore(source: .chatList)

        store.send(.report(.open(storyId: nil)))
        store.send(.report(.open(storyId: "story-1")))
        #expect(await waitUntil { store.state.report.isPresented })
        store.send(.report(.sheetAppeared))

        #expect(await waitUntil { !harness.analytics.events.isEmpty })
        #expect(
            harness.analytics.events == [
                AnalyticsEvent(
                    "client_report_sheet_opened",
                    ["target_type": "story", "target_id": "story-1", "source": "chatList"]
                )
            ]
        )
        #expect(harness.analytics.events.first?.screenName == "report")
    }

    @Test("같은 차례에 열기를 두 번 받아도 시트가 한 번 나타나면 열림 이벤트는 한 번이다")
    func opensOnceForRepeatedOpen() async throws {
        let harness = ReportHarness { _ in .init(status: 201) }
        let store = harness.makeStore()

        store.send(.report(.open(storyId: "story-1")))
        store.send(.report(.open(storyId: "story-2")))
        #expect(await waitUntil { store.state.report.isPresented })
        store.send(.report(.sheetAppeared))
        try await Task.sleep(for: .milliseconds(50))

        #expect(store.state.report.form?.storyId == "story-1")
        #expect(harness.analytics.named("client_report_sheet_opened").count == 1)
        #expect(harness.analytics.events.first?.properties["target_id"] == "story-1")
    }

    @Test("외부 진입으로 닫힌 뒤 다시 열면 앞선 제출이 끝날 때까지 신고하기를 막고 끝나면 보낼 수 있다")
    func reopenedSheetWaitsForPendingSubmission() async throws {
        let gate = Gate()
        let attempts = AttemptCounter()
        let harness = ReportHarness { _ in
            if attempts.next() == 1 { try await gate.wait() }
            return .init(status: 201)
        }
        let store = harness.makeStore()
        await submit(store, harness)
        store.send(.report(.dismissForExternalEntry))
        #expect(await waitUntil { !store.state.report.isPresented })

        store.send(.report(.open(storyId: "story-1")))
        store.send(.report(.selectReason(.etc)))
        #expect(await waitUntil { store.state.report.form?.reason == .etc })
        #expect(!store.state.report.canSubmit)
        store.send(.report(.submit))
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.stub.requests.count == 1)
        #expect(store.state.report.form?.isSending == false)

        gate.open()
        #expect(await waitUntil { store.state.report.canSubmit })
        #expect(store.state.report.form?.reason == .etc)
        store.send(.report(.submit))

        #expect(await waitUntil { !store.state.report.isPresented })
        #expect(harness.stub.requests.count == 2)
        #expect(harness.toasts.messages == [submittedToast, submittedToast])
    }

    @Test("느린 요청 중 연타해도 요청과 제출 이벤트는 한 번이고 접수되면 닫고 토스트를 띄운다")
    func submitsOnceAndCloses() async throws {
        let gate = Gate()
        let harness = ReportHarness { _ in
            try await gate.wait()
            return .init(status: 201)
        }
        let store = harness.makeStore()

        await submit(store, harness, detail: " \n ")
        #expect(await waitUntil { store.state.report.form?.isSending == true })
        store.send(.report(.submit))
        store.send(.report(.close))
        store.send(.report(.submit))
        try await Task.sleep(for: .milliseconds(50))

        #expect(harness.stub.requests.count == 1)
        #expect(store.state.report.form?.isSending == true)
        gate.open()

        #expect(await waitUntil { !store.state.report.isPresented })
        #expect(harness.toasts.messages == [submittedToast])
        #expect(
            harness.analytics.named("client_report_submitted") == [
                AnalyticsEvent(
                    "client_report_submitted",
                    ["target_type": "story", "target_id": "story-1", "reason": "SPAM", "has_detail": false]
                )
            ]
        )
        #expect(harness.analytics.named("client_report_failed").isEmpty)
    }

    @Test("상태가 반영되기 전에 제출과 닫기가 이어져도 요청은 한 번이고 잠금이 닫기보다 먼저 선다")
    func locksBeforeFollowingIntents() async throws {
        let gate = Gate()
        let harness = ReportHarness { _ in
            try await gate.wait()
            return .init(status: 201)
        }
        let store = harness.makeStore()
        store.send(.report(.open(storyId: "story-1")))
        store.send(.report(.selectReason(.spam)))
        #expect(await waitUntil { store.state.report.canSubmit })

        store.send(.report(.submit))
        store.send(.report(.submit))
        store.send(.report(.close))
        store.send(.report(.selectReason(.etc)))
        #expect(await waitUntil { harness.stub.requests.count == 1 })
        try await Task.sleep(for: .milliseconds(50))

        #expect(harness.stub.requests.count == 1)
        #expect(harness.analytics.named("client_report_submitted").count == 1)
        #expect(store.state.report.form?.isSending == true)
        #expect(store.state.report.form?.reason == .spam)
        gate.open()
        #expect(await waitUntil { !store.state.report.isPresented })
    }

    @Test("실패하면 입력을 남기고 실패 토스트와 이벤트를 낸 뒤 다시 보낼 수 있다")
    func keepsInputAndRetriesAfterFailure() async {
        let attempts = AttemptCounter()
        let harness = ReportHarness { _ in
            attempts.next() == 1 ? .json(#"{"status":404,"code":"NOT_FOUND"}"#, status: 404) : .init(status: 201)
        }
        let store = harness.makeStore()

        await submit(store, harness)

        #expect(await waitUntil { harness.toasts.messages == [failedToast] })
        #expect(await waitUntil { store.state.report.form?.isSending == false })
        #expect(store.state.report.form?.reason == .spam)
        #expect(store.state.report.form?.detail == "상세")
        #expect(
            harness.analytics.named("client_report_failed") == [
                AnalyticsEvent("client_report_failed", ["target_type": "story", "error_type": "Server"])
            ]
        )
        #expect(harness.analytics.nonFatals.isEmpty)

        store.send(.report(.submit))

        #expect(await waitUntil { !store.state.report.isPresented })
        #expect(harness.stub.requests.count == 2)
        #expect(harness.toasts.messages == [failedToast, submittedToast])
    }

    @Test("네트워크 실패는 non-fatal로 보고하지 않고 5xx는 보고한다")
    func reportsUnexpectedFailuresOnly() async {
        let harness = ReportHarness { _ in throw URLError(.notConnectedToInternet) }
        let store = harness.makeStore()
        await submit(store, harness)
        #expect(await waitUntil { harness.toasts.messages == [failedToast] })
        #expect(harness.analytics.nonFatals.isEmpty)

        let serverFailure = ReportHarness { _ in .init(status: 500) }
        let other = serverFailure.makeStore()
        await submit(other, serverFailure)

        #expect(await waitUntil { serverFailure.toasts.messages == [failedToast] })
        #expect(serverFailure.analytics.nonFatals == [.server(status: 500, code: nil, requestId: nil)])
    }

    @Test("전송 중 신고한 화면이 스택에서 빠져도 요청을 끝까지 보내고 결과 토스트를 띄운다")
    func finishesAfterStoreIsReleased() async {
        let gate = Gate()
        let completed = AttemptCounter()
        let harness = ReportHarness { _ in
            try await gate.wait()
            _ = completed.next()
            return .init(status: 201)
        }
        var store: ReportingStore? = harness.makeStore()
        weak let released = store
        if let store { await submit(store, harness) }
        #expect(await waitUntil { store?.state.report.form?.isSending == true })

        store = nil
        #expect(await waitUntil { released == nil })
        gate.open()

        #expect(await waitUntil { harness.toasts.messages == [submittedToast] })
        #expect(completed.count == 1)
    }

    @Test("외부 진입이 전송 중 시트를 닫아도 결과는 토스트로만 알린다")
    func externalEntryKeepsRequest() async {
        let gate = Gate()
        let harness = ReportHarness { _ in
            try await gate.wait()
            return .json(#"{"status":403,"code":"FORBIDDEN"}"#, status: 403)
        }
        let store = harness.makeStore()
        await submit(store, harness)
        #expect(await waitUntil { store.state.report.form?.isSending == true })

        store.send(.report(.dismissForExternalEntry))
        #expect(await waitUntil { !store.state.report.isPresented })
        gate.open()

        #expect(await waitUntil { harness.toasts.messages == [failedToast] })
        #expect(!store.state.report.isPresented)
        #expect(harness.analytics.named("client_report_failed").first?.properties["error_type"] == "AccountSuspended")
    }

    @Test("세션 종료로 취소한 뒤 요청이 실패로 끝나도 안내하지 않는다")
    func cancelledFailureIsSilent() async {
        let gate = Gate()
        let reports = IgnoringCancellationReports(gate: gate, result: .failure(.unauthorized))
        let analytics = AnalyticsLog()
        let toasts = ToastLog()
        let submitter = StoryReportSubmitter(
            reports: reports,
            analytics: analytics,
            crashes: analytics,
            showToast: { toasts.show($0) }
        )

        async let outcome = submitter.submit(StoryReportSubmission(storyId: "story-1", reason: .spam, detail: nil))
        #expect(await waitUntil { reports.started })
        submitter.cancelAll()
        gate.open()

        #expect(await outcome == .cancelled)
        #expect(toasts.messages.isEmpty)
        #expect(analytics.events.isEmpty)
    }

    @Test("세션 종료는 진행 중 제출을 취소하고 토스트와 실패 이벤트를 내지 않는다")
    func sessionEndCancelsSilently() async throws {
        let harness = ReportHarness { _ in
            try await Task.sleep(for: .seconds(30))
            return .init(status: 201)
        }
        let store = harness.makeStore()
        await submit(store, harness)
        #expect(await waitUntil { store.state.report.form?.isSending == true })

        harness.submitter.cancelAll()

        #expect(await waitUntil { store.state.report.form?.isSending == false })
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.toasts.messages.isEmpty)
        #expect(harness.analytics.named("client_report_failed").isEmpty)
    }
}
