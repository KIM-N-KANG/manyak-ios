import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import ManyakTesting
import Observation
import Synchronization
import Testing

@testable import ManyakCredit

@MainActor
@Suite("이프 충전 Store의 무료 충전 탭")
struct CreditChargeStoreTests {
    private let clock = ManualClock()
    private let attendance = FakeAttendanceClaimer()
    private let transactions = FakeCreditTransactionReader()
    private let analytics = AnalyticsLog()

    private func makeStore(
        members: FakeMemberCredit,
        policy: CreditPolicy? = .sample,
        initialTab: CreditChargeTab = .freeCharge,
        limiter: MemberCreditRefreshLimiter? = nil
    ) -> CreditChargeStore {
        CreditChargeStore(
            initialTab: initialTab,
            members: members,
            policy: StubPolicy(policy),
            attendance: attendance,
            transactions: transactions,
            purchases: PurchaseHarness().purchases,
            refreshLimiter: limiter ?? MemberCreditRefreshLimiter(clock: clock),
            analytics: analytics
        )
    }

    /// 화면을 열어 첫 조회를 `credit`으로 끝낸 Store입니다.
    private func loadedStore(
        _ credit: MemberCredit,
        limiter: MemberCreditRefreshLimiter? = nil
    ) async -> (CreditChargeStore, FakeMemberCredit) {
        let members = FakeMemberCredit()
        let store = makeStore(members: members, limiter: limiter)
        store.send(.appeared)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(credit))
        #expect(await waitUntil { store.state.inputs.memberCredit == credit })
        return (store, members)
    }

    private func returnFromBackground(_ store: CreditChargeStore) {
        store.send(.enteredBackground)
        store.send(.becameActive)
    }

    @Test("받기 전 잔액과 출석 여부는 0이나 미출석으로 바꾸지 않고 처음 보일 때 한 번만 읽는다")
    func firstLoad() async throws {
        let members = FakeMemberCredit()
        let store = makeStore(members: members)
        #expect(store.state.balance == nil)
        #expect(store.state.attendanceButton == .unknown)

        store.send(.appeared)
        store.send(.disappeared)
        store.send(.appeared)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        #expect(store.state.balance == nil)

        members.refreshes.resolve(.success(MemberCredit(balance: 3_230, attendedToday: false)))

        #expect(await waitUntil { store.state.balance == 3_230 })
        #expect(store.state.attendanceButton == .available)
        #expect(store.state.attendanceReward == 700)
        #expect(members.refreshes.callCount == 1)
        #expect(analytics.events.map(\.name) == ["client_creditCharge_viewed"])
    }

    @Test("포그라운드 복귀는 직전 성공 뒤 5초 안이면 생략하고 지나면 다시 읽는다")
    func foregroundInterval() async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))

        clock.advance(by: .seconds(4))
        returnFromBackground(store)
        try await Task.sleep(for: .milliseconds(50))
        #expect(members.refreshes.callCount == 1)

        clock.advance(by: .seconds(1))
        returnFromBackground(store)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        #expect(members.refreshes.callCount == 2)
    }

    @Test("KST 자정을 넘긴 뒤 돌아오면 다시 읽어 지난 날의 출석 완료를 풀어 준다")
    func midnightReturn() async throws {
        clock.setWallTime(try Date("2026-11-29T14:59:00Z", strategy: .iso8601))
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: true))
        #expect(store.state.attendanceButton == .attended)

        clock.advance(by: .seconds(120))
        returnFromBackground(store)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 100, attendedToday: false)))

        #expect(await waitUntil { store.state.attendanceButton == .available })
    }

    @Test("가려진 동안의 복귀, inactive에만 머문 전환, 진행 중 조회가 있을 때의 복귀는 요청하지 않는다")
    func foregroundOnlyWhileVisible() async throws {
        let members = FakeMemberCredit()
        let store = makeStore(members: members)
        store.send(.appeared)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })

        // 첫 조회가 끝나지 않았습니다.
        returnFromBackground(store)
        try await Task.sleep(for: .milliseconds(50))
        #expect(members.refreshes.callCount == 1)
        members.refreshes.resolve(.failure(.network))

        store.send(.becameActive)
        store.send(.disappeared)
        returnFromBackground(store)
        try await Task.sleep(for: .milliseconds(50))
        #expect(members.refreshes.callCount == 1)

        // 친구 초대에서 돌아오는 것만으로는 읽지 않습니다.
        store.send(.appeared)
        try await Task.sleep(for: .milliseconds(50))
        #expect(members.refreshes.callCount == 1)

        // 첫 조회가 실패했으므로 간격 없이 복귀에서 읽습니다.
        returnFromBackground(store)
        #expect(await waitUntil { members.refreshes.callCount == 2 })
    }

    @Test("화면을 닫았다 5초 안에 다시 열면 첫 로드를 생략하고 받아 둔 값을 보인다")
    func reopenWithinInterval() async throws {
        let limiter = MemberCreditRefreshLimiter(clock: clock)
        let credit = MemberCredit(balance: 100, attendedToday: false)
        let (_, members) = await loadedStore(credit, limiter: limiter)

        clock.advance(by: .seconds(2))
        let reopened = makeStore(members: members, limiter: limiter)
        reopened.send(.appeared)
        try await Task.sleep(for: .milliseconds(50))

        #expect(members.refreshes.callCount == 1)
        #expect(reopened.state.inputs.memberCredit == credit)
    }

    @Test("다른 화면이 회원 정보를 다시 읽어도 같은 값을 보인다")
    func observesMemberCredit() async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))

        members.memberCredit = MemberCredit(balance: 40, attendedToday: true)

        #expect(await waitUntil { store.state.balance == 40 })
        #expect(store.state.attendanceButton == .attended)
    }

    @Test("출석 여부를 모르거나 출석을 마쳤으면 출석 요청을 보내지 않는다", arguments: [nil, true])
    func attendanceBlocked(attendedToday: Bool?) async throws {
        let members = FakeMemberCredit(attendedToday.map { MemberCredit(balance: 0, attendedToday: $0) })
        let store = makeStore(members: members)

        store.send(.claimAttendance)
        try await Task.sleep(for: .milliseconds(50))

        #expect(attendance.calls.callCount == 0)
    }

    @Test(
        "지급과 이미 출석 모두 결과를 안내하고 회원 정보를 다시 읽은 뒤 잠금을 풀어 출석 완료가 된다",
        arguments: [
            (AttendanceResult.rewarded(amount: 700), AttendanceOutcome.rewarded(amount: 700)),
            (.alreadyAttended, .alreadyAttended),
        ]
    )
    func attendanceSucceeds(result: AttendanceResult, outcome: AttendanceOutcome) async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))
        let effects = EffectLog(store)

        store.send(.claimAttendance)
        store.send(.claimAttendance)
        #expect(await waitUntil { store.state.attendanceButton == .claiming })
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })

        attendance.calls.resolve(.success(result))
        #expect(await waitUntil { effects.received == [.attendance(outcome)] })
        // 5초가 지나지 않았어도 출석 뒤에는 다시 읽고, 그동안 버튼은 잠긴 채입니다.
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        #expect(store.state.attendanceButton == .claiming)

        members.refreshes.resolve(.success(MemberCredit(balance: 800, attendedToday: true)))

        #expect(await waitUntil { store.state.attendanceButton == .attended })
        #expect(store.state.balance == 800)
        #expect(attendance.calls.callCount == 1)
        #expect(analytics.events.map(\.name).filter { $0 == "client_creditCharge_attendanceButton_clicked" }.count == 1)
    }

    @Test("출석이 실패하면 실패를 안내하고 잠금을 풀어 다시 누를 수 있다")
    func attendanceFails() async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))
        let effects = EffectLog(store)

        store.send(.claimAttendance)
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.failure(.network))

        #expect(await waitUntil { effects.received == [.attendance(.failed)] })
        #expect(await waitUntil { store.state.attendanceButton == .available })
        #expect(members.refreshes.callCount == 1)

        store.send(.claimAttendance)
        #expect(await waitUntil { attendance.calls.callCount == 2 })
    }

    @Test("출석이 성공하면 그 뒤 회원 정보를 다시 읽지 못해도 출석 완료로 두고 다음 조회 결과를 따른다")
    func attendanceSucceedsWithoutRefresh() async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))

        store.send(.claimAttendance)
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.success(.rewarded(amount: 700)))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.failure(.network))

        #expect(await waitUntil { !store.state.isClaimingAttendance })
        #expect(store.state.attendanceButton == .attended)

        store.send(.claimAttendance)
        try await Task.sleep(for: .milliseconds(50))
        #expect(attendance.calls.callCount == 1)

        // 다음 날 돌아와 서버가 미출석이라고 하면 다시 누를 수 있습니다.
        clock.advance(by: .seconds(5))
        returnFromBackground(store)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 800, attendedToday: false)))
        #expect(await waitUntil { store.state.attendanceButton == .available })
    }

    @Test("출석 전에 시작한 조회의 응답은 출석 결과를 덮지 않는다")
    func staleRefreshAfterAttendance() async throws {
        // 기준 저장소는 늦게 온 앞 요청의 응답을 저장하지 않는다고 보고 Store가 받는 직접 결과만 확인합니다.
        let members = OrderedMembers(MemberCredit(balance: 100, attendedToday: false))
        let store = CreditChargeStore(
            initialTab: .freeCharge,
            members: members,
            policy: StubPolicy(.sample),
            attendance: attendance,
            transactions: transactions,
            purchases: PurchaseHarness().purchases,
            refreshLimiter: MemberCreditRefreshLimiter(clock: clock),
            analytics: analytics
        )
        store.send(.appeared)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })

        store.send(.claimAttendance)
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.success(.rewarded(amount: 700)))
        #expect(await waitUntil { members.refreshes.waitingCount == 2 })

        members.refreshes.resolve(.success(MemberCredit(balance: 55, attendedToday: false)))
        try await Task.sleep(for: .milliseconds(50))
        #expect(store.state.balance == 100)
        #expect(store.state.attendanceButton == .claiming)

        members.refreshes.resolve(.success(MemberCredit(balance: 800, attendedToday: true)))

        #expect(await waitUntil { store.state.balance == 800 })
        #expect(await waitUntil { store.state.attendanceButton == .attended })
    }

    @Test("당겨서 새로고침은 간격 없이 읽고 실패하면 받아 둔 잔액을 두고 안내한다")
    func pullToRefresh() async throws {
        let (store, members) = await loadedStore(MemberCredit(balance: 100, attendedToday: false))
        let effects = EffectLog(store)

        store.send(.pullToRefresh(.freeCharge))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.failure(.network))

        #expect(await waitUntil { store.state.finishedPullToRefreshes == 1 })
        #expect(effects.received == [.refreshFailed])
        #expect(store.state.balance == 100)

        store.send(.pullToRefresh(.freeCharge))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 50, attendedToday: false)))

        #expect(await waitUntil { store.state.finishedPullToRefreshes == 2 })
        #expect(store.state.balance == 50)
        #expect(effects.received == [.refreshFailed])
    }

    @Test("처음 탭은 라우트 값을 따르고 이후 선택은 화면 상태이며 바뀔 때만 기록한다")
    func tabSelection() async throws {
        let store = makeStore(members: FakeMemberCredit(), initialTab: .history)
        #expect(store.state.selectedTab == .history)

        store.send(.selectTab(.history))
        store.send(.selectTab(.freeCharge))

        #expect(await waitUntil { store.state.selectedTab == .freeCharge })
        #expect(analytics.events.map(\.name) == ["client_creditCharge_tab_selected"])
        #expect(analytics.events.first?.properties == ["tab": "free"])
    }

    @Test("정책을 받지 못했으면 보상액을 정하지 않고 받으면 반영한다")
    func attendanceRewardFollowsPolicy() async throws {
        let members = FakeMemberCredit()
        let policy = StubPolicy(nil)
        let store = CreditChargeStore(
            initialTab: .freeCharge,
            members: members,
            policy: policy,
            attendance: attendance,
            transactions: transactions,
            purchases: PurchaseHarness().purchases,
            refreshLimiter: MemberCreditRefreshLimiter(clock: clock),
            analytics: analytics
        )
        store.send(.appeared)
        #expect(store.state.attendanceReward == nil)

        policy.policy = .sample

        #expect(await waitUntil { store.state.attendanceReward == 700 })
    }
}

/// 다시 읽기 결과를 저장하지 않는 회원 정보 대역입니다. 응답 순서를 지키는 저장소에서 늦은 응답이 버려진 경우입니다.
@MainActor
@Observable
final class OrderedMembers: MemberCreditAccess {
    let memberCredit: MemberCredit?
    @ObservationIgnored let refreshes = PendingCalls<MemberCredit>()

    init(_ memberCredit: MemberCredit?) {
        self.memberCredit = memberCredit
    }

    func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        try await refreshes.call()
    }
}

@MainActor
@Observable
final class StubPolicy: CreditPolicyAccess {
    var policy: CreditPolicy?

    init(_ policy: CreditPolicy?) {
        self.policy = policy
    }
}

extension CreditPolicy {
    static let sample = CreditPolicy(
        signupReward: 3_000,
        inviteReward: 1_000,
        inviteMonthlyCap: 10,
        attendanceReward: 700,
        storyCreationCost: 100,
        chatImageCost: 0
    )
}

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

/// Store가 내보낸 Effect를 도착 순서대로 모읍니다.
@MainActor
final class EffectLog {
    private(set) var received: [CreditChargeEffect] = []

    init(_ store: CreditChargeStore) {
        Task { [weak self] in
            for await effect in store.effects() {
                self?.received.append(effect)
            }
        }
    }
}
