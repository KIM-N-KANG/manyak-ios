import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakCreate

extension StoryCompletionTests {
    /// 복구 조회 하나에 `status`로 답하고 그 확인이 끝나기를 기다립니다. 다시 보내지 않는 답에만 씁니다.
    private func refreshAnswering(_ status: CreationRequestStatus, on repository: CreationProgressRepository) async {
        let refresh = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(status))
        await refresh.value
    }

    /// 복구 조회 하나에 진행 중으로 답하고 같은 요청을 다시 보내기를 기다립니다. 재전송 응답은 호출한 쪽이 줍니다.
    private func refreshExpectingResend() async -> Task<Void, Never> {
        let refresh = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(.pending))
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        return refresh
    }

    @Test("서버에 진행 중으로 멈추면 마지막 전송 310초 뒤마다 같은 요청을 두 번까지 다시 보내고, 그래도 끝나지 않으면 일반 실패로 초안을 되돌린다")
    func resendsStuckRequestThenGivesUp() async throws {
        let changes = ChangeLog(repository.changes())
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.network))
        #expect(await waitUntil { repository.runningCompletionCount == 0 })

        clock.advance(by: .seconds(309))
        await refreshAnswering(.pending, on: repository)
        #expect(requests.sentCommands == [Self.command])

        clock.advance(by: .seconds(1))
        let first = await refreshExpectingResend()
        #expect(requests.sentCommands == [Self.command, Self.command])
        requests.completions.resolve(.failure(.network))
        await first.value

        clock.advance(by: .seconds(309))
        await refreshAnswering(.pending, on: repository)
        #expect(requests.sentCommands.count == 2)

        // 서버가 아직 회수하지 않아 진행 중 충돌로 거절해도 곧바로 또 보내지 않습니다.
        clock.advance(by: .seconds(1))
        let second = await refreshExpectingResend()
        requests.completions.resolve(.failure(.server(status: 409, code: "CONFLICT", requestId: nil)))
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(.pending))
        await second.value
        #expect(requests.sentCommands.count == 3)
        #expect(try await requestRows().map(\.status) == [.pending])

        clock.advance(by: .seconds(310))
        await refreshAnswering(.pending, on: repository)
        #expect(await waitUntil { changes.received.last == .completionFailed(.failed) })
        #expect(requests.sentCommands.count == 3)
        #expect(try await requestRows().isEmpty)
        let returned = try #require(try await store.pendingCreation(draftId: "d1", ownerId: "a"))
        #expect(returned.stage == .storyDraft)
        #expect(returned.completionCommand.map { $0.contains("\"c1\"") } == true)
    }

    @Test("서버에 없어 다시 보낸 요청은 제출 시각이 아니라 그 전송부터 기다린 뒤 멈춘 요청으로 다시 보낸다")
    func waitsFromResendAfterNotFound() async throws {
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.network))
        #expect(await waitUntil { repository.runningCompletionCount == 0 })

        clock.advance(by: .seconds(600))
        let notFound = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.network))
        await notFound.value
        #expect(requests.sentCommands.count == 2)

        clock.advance(by: .seconds(5))
        await refreshAnswering(.pending, on: repository)
        #expect(requests.sentCommands.count == 2)

        clock.advance(by: .seconds(305))
        let resend = await refreshExpectingResend()
        #expect(requests.sentCommands.count == 3)
        requests.completions.resolve(.success(CompletedStory(id: "s1", title: "완성")))
        await resend.value
    }

    @Test("다음 실행에서는 저장된 제출 시각으로 기다린 시간을 재어, 이미 지났으면 첫 확인에서 다시 보내고 완성을 기록한다")
    func resendsStuckRequestAfterRelaunch() async throws {
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.network))
        #expect(await waitUntil { repository.runningCompletionCount == 0 })

        clock.advance(by: .seconds(400))
        let repository = relaunched()
        let refresh = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(.pending))
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        #expect(requests.sentCommands == [Self.command, Self.command])

        requests.completions.resolve(.success(CompletedStory(id: "s1", title: "완성")))
        await refresh.value
        #expect(await repository.completionRequests().map(\.status) == [.completed(storyId: "s1", title: "완성")])
    }
}

@Suite("멈춘 완성 요청 재전송 규칙")
struct StuckCompletionResendTests {
    private let clock = ManualClock()

    @Test("이 실행에서 보낸 적이 없으면 제출 시각부터 310초를 기다린다")
    func waitsFromSubmission() {
        let submittedAt = clock.now()
        let rule = StuckCompletionResend()
        let at = { (seconds: TimeInterval) in
            rule.decide(
                submittedAt: submittedAt,
                now: submittedAt.addingTimeInterval(seconds),
                continuousNow: clock.continuousNow()
            )
        }
        #expect(at(309) == .wait)
        #expect(at(310) == .resend)
    }

    @Test("이 실행에서 보냈으면 벽시계가 바뀌어도 그 전송부터 단조 시계로 재고, 두 번 다시 보낸 뒤에는 포기한다")
    func waitsFromLastSendOnMonotonicClock() {
        let sent = StuckCompletionResend().sent(at: clock.continuousNow())
        let farFuture = clock.now().addingTimeInterval(86_400)
        #expect(sent.decide(submittedAt: clock.now(), now: farFuture, continuousNow: clock.continuousNow()) == .wait)

        clock.advance(by: .seconds(310))
        #expect(
            sent.decide(submittedAt: clock.now(), now: clock.now(), continuousNow: clock.continuousNow()) == .resend
        )
        let twice = sent.countingResend().countingResend()
        #expect(
            twice.decide(submittedAt: clock.now(), now: clock.now(), continuousNow: clock.continuousNow()) == .giveUp
        )
    }
}
