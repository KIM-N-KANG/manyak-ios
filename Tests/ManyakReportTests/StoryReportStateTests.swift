import Testing

@testable import ManyakReport

@Suite("신고 상태 전이")
struct StoryReportStateTests {
    private func reduce(
        _ events: [StoryReportEvent],
        from state: StoryReportState = StoryReportState()
    ) -> StoryReportState {
        events.reduce(state) { $0.reduced($1) }
    }

    private let sending: [StoryReportEvent] = [
        .opened(storyId: "story-1"), .reasonSelected(.spam), .detailChanged("상세"), .submitStarted,
    ]

    @Test("연 순간의 대상을 고정하고 이미 열려 있으면 다시 열지 않는다")
    func opensOnceWithTarget() {
        let state = reduce([.opened(storyId: "story-1"), .reasonSelected(.etc), .opened(storyId: "story-2")])

        #expect(state.form?.storyId == "story-1")
        #expect(state.form?.reason == .etc)
    }

    @Test("닫은 뒤 다시 열면 사유 미선택과 빈 상세로 시작한다")
    func reopensEmpty() {
        let state = reduce([
            .opened(storyId: "story-1"), .reasonSelected(.spam), .detailChanged("상세"), .closed,
            .opened(storyId: "story-1"),
        ])

        #expect(state.form == StoryReportState().reduced(.opened(storyId: "story-1")).form)
        #expect(state.form?.reason == nil)
        #expect(state.form?.detail == "")
    }

    @Test("사유를 고르기 전에는 제출할 수 없고 제출 시작도 무시한다")
    func requiresReason() {
        let state = reduce([.opened(storyId: "story-1"), .submitStarted])

        #expect(!state.canSubmit)
        #expect(state.form?.isSending == false)
        #expect(!state.isSubmissionPending)
    }

    @Test("상세 입력에 UTF-16 500 상한을 적용하고 글자 수를 같은 단위로 보인다")
    func limitsDetail() {
        let state = reduce([.opened(storyId: "story-1"), .detailChanged(String(repeating: "👍", count: 300))])

        #expect(state.form?.detail == String(repeating: "👍", count: 250))
        #expect(state.form?.detailLength == 500)
    }

    @Test("전송 중에는 사유, 상세와 닫기를 무시한다")
    func locksWhileSending() {
        let state = reduce(sending + [.reasonSelected(.etc), .detailChanged("바뀐 상세"), .closed])

        #expect(state.form?.isSending == true)
        #expect(state.form?.reason == .spam)
        #expect(state.form?.detail == "상세")
        #expect(!state.canSubmit)
    }

    @Test("접수되면 닫는다")
    func closesOnSuccess() {
        #expect(!reduce(sending + [.submitFinished(.submitted)]).isPresented)
    }

    @Test("실패하거나 취소되면 전송 중만 풀고 사유와 상세를 남긴다", arguments: [StoryReportOutcome.failed(.network), .cancelled])
    func keepsInputOnFailure(outcome: StoryReportOutcome) {
        let state = reduce(sending + [.submitFinished(outcome)])

        #expect(state.form?.isSending == false)
        #expect(state.canSubmit)
        #expect(state.form?.reason == .spam)
        #expect(state.form?.detail == "상세")
    }

    @Test("외부 진입은 전송 중에도 닫고 늦게 온 결과로 다시 연 폼을 닫지 않는다")
    func externalEntryClosesWhileSending() {
        let dismissed = reduce(sending + [.dismissedForExternalEntry])
        let reopened = reduce(
            [.opened(storyId: "story-1"), .reasonSelected(.etc), .submitFinished(.submitted)],
            from: dismissed
        )

        #expect(!dismissed.isPresented)
        #expect(reopened.form?.reason == .etc)
    }

    @Test("외부 진입으로 닫힌 뒤 다시 연 폼은 앞선 제출의 결과가 올 때까지 제출할 수 없다")
    func reopenedFormWaitsForPendingSubmission() {
        let reopened = reduce(
            sending + [.dismissedForExternalEntry, .opened(storyId: "story-1"), .reasonSelected(.etc)]
        )
        let finished = reopened.reduced(.submitFinished(.failed(.network)))

        #expect(reopened.isSubmissionPending)
        #expect(!reopened.canSubmit)
        #expect(reopened.form?.isSending == false)
        #expect(!finished.isSubmissionPending)
        #expect(finished.canSubmit)
        #expect(finished.form?.reason == .etc)
    }

    @Test("전송 변환 뒤 상세가 없으면 null로 보낸다")
    func buildsSubmission() {
        let blank = reduce([.opened(storyId: "story-1"), .reasonSelected(.inappropriate), .detailChanged(" \n ")])
        let written = blank.reduced(.detailChanged(" 상세 "))

        #expect(
            blank.form?.submission == StoryReportSubmission(storyId: "story-1", reason: .inappropriate, detail: nil)
        )
        #expect(written.form?.submission?.detail == " 상세 ")
    }
}
