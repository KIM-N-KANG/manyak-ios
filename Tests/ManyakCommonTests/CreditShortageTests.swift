import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon

/// `send` 뒤의 Intent 처리와 작업 결과는 따로 메인 액터에 도착하고 Intent는 앞 Event가 반영되기 전 `state`를 볼 수 있습니다.
/// 그래서 다음 Intent는 화면이 버튼을 보일 상태가 된 뒤에, 대역의 결과는 앞 Intent가 처리되고 호출이 도착한 뒤에 보냅니다.
/// 같은 작업을 다시 시작하거나 일어나지 않아야 할 호출을 확인할 때는 Store의 작업이 모두 끝나기를 기다립니다.
@MainActor
@Suite("이프 부족 절차")
struct CreditShortageTests {
    private let attendance = FakeAttendanceClaimer()

    private func makeStore(
        _ members: FakeMemberCredit,
        leave: @escaping ShortageStore.Controller.Leave = { _ in true }
    ) -> ShortageStore {
        ShortageStore(
            controller: CreditShortageController(
                attendance: attendance,
                members: members,
                event: { .shortage($0) },
                effect: { .attendance($0) }
            ),
            leave: leave
        )
    }

    @Test("열 때 회원 정보를 다시 읽고 오늘 미출석으로 확인되면 출석 버튼을 보인다")
    func openRefreshesMemberCredit() async {
        let members = FakeMemberCredit()
        let store = makeStore(members)

        store.send(.shortage(.open))

        #expect(await waitUntil { store.state.shortage.sheet != nil && members.refreshes.waitingCount == 1 })
        #expect(store.state.shortage.sheet?.showsAttendance == false)
        members.refreshes.resolve(.success(MemberCredit(balance: 10, attendedToday: false)))
        #expect(await waitUntil { store.state.shortage.sheet?.showsAttendance == true })
    }

    @Test(
        "오늘 출석했거나 출석 여부를 모르면 출석 버튼을 숨기고 출석 요청을 보내지 않는다",
        arguments: [MemberCredit(balance: 10, attendedToday: true), nil]
    )
    func hidesAttendanceUnlessNotAttended(credit: MemberCredit?) async {
        let members = FakeMemberCredit(credit)
        let store = makeStore(members)

        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.isPresented && members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(credit.map { .success($0) } ?? .failure(.network))
        store.send(.shortage(.claimAttendance))

        #expect(await waitUntil { store.handledIntents.last == .claimAttendance && !store.hasRunningTasks })
        #expect(store.state.shortage.sheet?.showsAttendance == false)
        #expect(attendance.calls.callCount == 0)
    }

    @Test(
        "출석 보상과 이미 출석한 결과 모두 결과를 안내하고 시트를 닫은 뒤 회원 정보를 다시 읽는다",
        arguments: [
            (AttendanceResult.rewarded(amount: 250), AttendanceOutcome.rewarded(amount: 250)),
            (.alreadyAttended, .alreadyAttended),
        ]
    )
    func attendanceSuccessClosesSheet(result: AttendanceResult, outcome: AttendanceOutcome) async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let store = await openedStore(members)

        store.send(.shortage(.claimAttendance))
        #expect(
            await waitUntil {
                store.state.shortage.sheet?.phase == .claimingAttendance && attendance.calls.waitingCount == 1
            }
        )
        attendance.calls.resolve(.success(result))

        #expect(
            await waitUntil { store.state.shortage.sheet == nil && store.effectsReceived == [.attendance(outcome)] }
        )
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
    }

    @Test("출석 성공 뒤 회원 정보 재조회가 끝나지 않아도 다시 연 시트의 충전은 바로 시작한다")
    func chargeAfterAttendanceIsNotBlocked() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let leaves = Mutex(0)
        let store = await openedStore(members) { _ throws(CancellationError) -> Bool in
            leaves.withLock { $0 += 1 }
            return true
        }
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.success(.rewarded(amount: 250)))
        #expect(
            await waitUntil {
                store.state.shortage.sheet == nil && members.refreshes.waitingCount == 1 && !store.hasRunningTasks
            }
        )

        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.isPresented })
        store.send(.shortage(.charge))

        #expect(await waitUntil { leaves.withLock { $0 } == 1 && store.state.shortage.sheet == nil })
    }

    @Test("출석 요청 중에 회원 정보가 출석 완료로 와도 요청 중인 출석 버튼을 숨기지 않는다")
    func refreshDuringClaimKeepsButton() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let store = makeStore(members)
        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.sheet?.showsAttendance == true })
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 && members.refreshes.waitingCount == 1 })

        members.refreshes.resolve(.success(MemberCredit(balance: 10, attendedToday: true)))

        #expect(await waitUntil { members.refreshes.waitingCount == 0 })
        #expect(
            await waitUntil(timeout: .milliseconds(200)) { store.state.shortage.sheet?.showsAttendance == false }
                == false
        )
        #expect(await waitUntil { store.state.shortage.sheet?.phase == .claimingAttendance })
    }

    @Test("출석이 실패하면 시트를 유지하고 실패를 안내하며 다시 누르면 새로 요청한다")
    func attendanceFailureKeepsSheet() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let store = await openedStore(members)

        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.failure(.network))

        #expect(
            await waitUntil {
                store.effectsReceived == [.attendance(.failed)] && store.state.shortage.sheet?.phase == .idle
                    && !store.hasRunningTasks
            }
        )
        #expect(store.state.shortage.sheet?.showsAttendance == true)
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.callCount == 2 })
    }

    @Test("출석 요청 중에는 연타, 닫기와 충전을 막는다")
    func locksWhileClaiming() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let leaves = Mutex(0)
        let store = await openedStore(members) { _ in
            leaves.withLock { $0 += 1 }
            return true
        }

        store.send(.shortage(.claimAttendance))
        store.send(.shortage(.claimAttendance))
        store.send(.shortage(.close))
        store.send(.shortage(.charge))

        #expect(
            await waitUntil {
                store.handledIntents.last == .charge && attendance.calls.waitingCount == 1
                    && store.state.shortage.sheet?.phase == .claimingAttendance
            }
        )
        // 실패로 끝내 시트가 남는지 보면 닫기가 무시됐는지 알 수 있고, 작업이 모두 끝난 뒤의 호출 수로 연타와 충전이 막혔는지 확인합니다.
        attendance.calls.resolve(.failure(.network))
        #expect(
            await waitUntil {
                store.effectsReceived == [.attendance(.failed)] && store.state.shortage.sheet?.phase == .idle
                    && !store.hasRunningTasks
            }
        )
        #expect(attendance.calls.callCount == 1)
        #expect(leaves.withLock { $0 } == 0)
    }

    @Test("떠나지 못하면 시트에 머물고 떠나면 이동 Effect 뒤에 시트를 닫는다")
    func chargeClosesOnlyWhenLeft() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: true))
        let saves = PendingCalls<Void>()
        let store = await openedStore(members) { output throws(CancellationError) -> Bool in
            guard case .success = try await saves.call() else { return false }
            await output.emit(.openCharge)
            return true
        }

        store.send(.shortage(.charge))
        #expect(await waitUntil { saves.waitingCount == 1 && store.state.shortage.sheet?.phase == .charging })
        store.send(.shortage(.close))
        // 닫기가 저장 실패 뒤에 처리되면 충전이 끝난 시트를 정상으로 닫으므로 충전 중에 처리된 것을 확인하고 결과를 줍니다.
        #expect(await waitUntil { store.handledIntents.last == .close })
        saves.resolve(.failure(.unknown))
        #expect(await waitUntil { store.state.shortage.sheet?.phase == .idle && !store.hasRunningTasks })
        #expect(store.effectsReceived.isEmpty)

        store.send(.shortage(.charge))
        #expect(await waitUntil { saves.waitingCount == 1 })
        saves.resolve(.success(()))
        #expect(await waitUntil { store.state.shortage.sheet == nil && store.effectsReceived == [.openCharge] })
    }

    @Test("충전 준비 중 외부 진입으로 닫히면 이동 Effect를 내지 않는다")
    func externalEntryCancelsCharge() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: true))
        let saves = PendingCalls<Void>()
        let store = makeStore(members) { output throws(CancellationError) -> Bool in
            _ = try await saves.call()
            await output.emit(.openCharge)
            return true
        }
        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.isPresented })
        store.send(.shortage(.charge))
        #expect(await waitUntil { saves.waitingCount == 1 && store.state.shortage.sheet?.phase == .charging })

        store.send(.shortage(.dismissForExternalEntry))

        #expect(await waitUntil { store.state.shortage.sheet == nil && saves.waitingCount == 0 })
        #expect(saves.resolve(.success(())) == false)
        #expect(store.effectsReceived.isEmpty)
    }

    @Test("충전 시작이 반영되기 전의 state로 외부 진입을 처리해도 충전 이동을 취소한다")
    func externalEntryCancelsChargeBeforeStartIsReduced() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: true))
        let saves = PendingCalls<Void>()
        let store = await openedStore(members) { output throws(CancellationError) -> Bool in
            _ = try await saves.call()
            await output.emit(.openCharge)
            return true
        }
        let beforeCharge = store.state.shortage
        store.send(.shortage(.charge))
        #expect(await waitUntil { saves.waitingCount == 1 })

        store.send(.shortageSeeing(.dismissForExternalEntry, beforeCharge))

        #expect(
            await waitUntil {
                store.state.shortage.sheet == nil && saves.waitingCount == 0 && !store.hasRunningTasks
            }
        )
        #expect(saves.resolve(.success(())) == false)
        #expect(store.effectsReceived.isEmpty)
    }

    @Test("앞 Event가 반영되기 전의 state로 처리해도 출석과 충전은 겹치지 않는다")
    func attendanceAndChargeNeverOverlap() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let saves = PendingCalls<Void>()
        let leaves = Mutex(0)
        let store = await openedStore(members) { _ throws(CancellationError) -> Bool in
            leaves.withLock { $0 += 1 }
            _ = try await saves.call()
            return false
        }
        let idle = store.state.shortage

        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        store.send(.shortageSeeing(.charge, idle))
        #expect(await waitUntil { store.handledIntents.last == .charge })
        attendance.calls.resolve(.failure(.network))
        #expect(
            await waitUntil {
                store.effectsReceived == [.attendance(.failed)] && store.state.shortage.sheet?.phase == .idle
                    && !store.hasRunningTasks
            }
        )
        #expect(leaves.withLock { $0 } == 0)

        store.send(.shortage(.charge))
        #expect(await waitUntil { saves.waitingCount == 1 })
        store.send(.shortageSeeing(.claimAttendance, idle))
        #expect(await waitUntil { store.handledIntents.last == .claimAttendance })
        saves.resolve(.failure(.unknown))
        #expect(await waitUntil { store.state.shortage.sheet?.phase == .idle && !store.hasRunningTasks })
        #expect(attendance.calls.callCount == 1)
    }

    @Test("출석 중 외부 진입으로 닫혀도 화면이 남아 있으면 요청을 끝까지 보내고 결과를 안내한다")
    func externalEntryKeepsAttendance() async {
        let members = FakeMemberCredit(MemberCredit(balance: 10, attendedToday: false))
        let store = await openedStore(members)
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })

        store.send(.shortage(.dismissForExternalEntry))
        #expect(await waitUntil { store.state.shortage.sheet == nil })
        attendance.calls.resolve(.success(.rewarded(amount: 250)))

        #expect(await waitUntil { store.effectsReceived == [.attendance(.rewarded(amount: 250))] })
        #expect(store.state.shortage.sheet == nil)
    }

    @Test("출석 결과 안내 문구는 공통 표현을 따른다")
    func outcomeMessages() {
        #expect(AttendanceOutcome.rewarded(amount: 1250).message == "출석 체크 보상으로 1250 이프를 받았어요")
        #expect(AttendanceOutcome.alreadyAttended.message == "오늘은 이미 출석 체크했어요")
        #expect(AttendanceOutcome.failed.message == "출석 체크에 실패했어요")
    }

    @Test(
        "잔액과 적용가를 모두 알고 잔액이 적을 때만 요청 전에 막는다",
        arguments: [
            (Int?.some(10), Int?.some(20), true),
            (20, 20, false),
            (nil, 20, false),
            (10, nil, false),
        ]
    )
    func precheck(balance: Int?, cost: Int?, blocks: Bool) {
        #expect(CreditPrecheck.blocks(balance: balance, appliedCost: cost) == blocks)
    }

    @Test("체험 잔여는 서버 사용량으로 계산하고 한도가 없으면 무제한이다")
    func trialUsage() {
        #expect(TrialUsage(used: 2, limit: 5).remaining == 3)
        #expect(TrialUsage(used: 1, limit: 1).isFree == false)
        #expect(TrialUsage(used: 7, limit: 5).remaining == 0)
        #expect(TrialUsage(used: 9, limit: nil).remaining == nil)
        #expect(TrialUsage(used: 9, limit: nil).isFree)
    }

    /// 시트를 열고 열 때의 회원 정보 재조회까지 끝낸 Store입니다.
    private func openedStore(
        _ members: FakeMemberCredit,
        leave: @escaping ShortageStore.Controller.Leave = { _ in true }
    ) async -> ShortageStore {
        let store = makeStore(members, leave: leave)
        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.isPresented && members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(members.memberCredit ?? MemberCredit(balance: 0, attendedToday: false)))
        #expect(await waitUntil { !store.hasRunningTasks })
        return store
    }
}

/// 부족 시트를 쓰는 화면 Store의 최소 형태입니다. 실제 소비 화면처럼 자기 State에 부족 상태를 둡니다.
@MainActor
final class ShortageStore: MviStore<
    ShortageStore.Intent, ShortageStore.Event, ShortageStore.State, ShortageStore.Effect
>
{
    enum Intent: Sendable {
        case shortage(CreditShortageIntent)
        /// 앞 Intent가 보낸 Event가 아직 반영되지 않은 `state`로 처리하는 경우를 그 `state`를 넘겨 재현합니다.
        case shortageSeeing(CreditShortageIntent, CreditShortageState)
    }

    enum Event: Sendable {
        case shortage(CreditShortageEvent)
    }

    struct State {
        var shortage = CreditShortageState()
    }

    enum Effect: Equatable, Sendable {
        case attendance(AttendanceOutcome)
        case openCharge
    }

    typealias Controller = CreditShortageController<Event, Effect>

    private let controller: Controller
    private let leave: Controller.Leave
    private(set) var effectsReceived: [Effect] = []
    /// 처리를 마친 Intent입니다. 상태를 바꾸지 않고 끝나는 Intent가 처리됐는지 기다릴 때 씁니다.
    private(set) var handledIntents: [CreditShortageIntent] = []

    init(controller: Controller, leave: @escaping Controller.Leave) {
        self.controller = controller
        self.leave = leave
        super.init(initialState: State())
        Task { [weak self] in
            guard let stream = self?.effects() else { return }
            for await effect in stream {
                self?.effectsReceived.append(effect)
            }
        }
    }

    override func handle(_ intent: Intent) async {
        switch intent {
        case .shortage(let shortageIntent):
            controller.handle(shortageIntent, state: state.shortage, store: self, leave: leave)
            handledIntents.append(shortageIntent)
        case .shortageSeeing(let shortageIntent, let staleState):
            controller.handle(shortageIntent, state: staleState, store: self, leave: leave)
            handledIntents.append(shortageIntent)
        }
    }

    override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
        var next = state
        switch event {
        case .shortage(let shortageEvent):
            next.shortage = state.shortage.reduced(shortageEvent)
        }
        return next
    }
}
