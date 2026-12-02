import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

/// 초대 화면 Store 테스트의 요청 대역입니다. 등록 결과는 테스트가 끝낼 때까지 붙잡습니다.
final class FakeInviteRequests: InviteRequests {
    private let state = Mutex<(info: DomainResult<InviteInfo>, codes: [String])>(
        (.success(InviteInfo(code: "AB3XK9QZ", monthlyRewardCount: 2, monthlyRewardLimit: 10)), [])
    )
    let redemptions = AsyncGate<DomainResult<InviteRedemption>>()

    var redeemedCodes: [String] { state.withLock { $0.codes } }

    func setInfo(_ info: DomainResult<InviteInfo>) {
        state.withLock { $0.info = info }
    }

    func invite() async throws(CancellationError) -> DomainResult<InviteInfo> {
        state.withLock { $0.info }
    }

    func redeem(_ code: String) async throws(CancellationError) -> DomainResult<InviteRedemption> {
        state.withLock { $0.codes.append(code) }
        return await redemptions.wait()
    }
}

/// 기다리는 호출을 테스트가 정한 값으로 끝냅니다.
final class AsyncGate<Value: Sendable>: Sendable {
    private let waiters = Mutex<[CheckedContinuation<Value, Never>]>([])

    var waitingCount: Int { waiters.withLock { $0.count } }

    func wait() async -> Value {
        await withCheckedContinuation { continuation in waiters.withLock { $0.append(continuation) } }
    }

    func finish(_ value: Value) {
        waiters.withLock { $0.isEmpty ? nil : $0.removeFirst() }?.resume(returning: value)
    }
}

final class CountingProfileRefresh: InviteProfileRefreshing {
    private let count = Mutex(0)
    var refreshCount: Int { count.withLock { $0 } }

    func refresh() async throws(CancellationError) -> DomainResult<MemberProfile> {
        count.withLock { $0 += 1 }
        return .failure(.network)
    }
}

@MainActor
final class FakeOnboardingRecord: InviteOnboardingRecording {
    private(set) var acknowledgeCount = 0

    func acknowledge() {
        acknowledgeCount += 1
    }
}

@Suite("초대 코드 규칙")
struct InviteCodeTests {
    @Test("영문과 숫자만 남기고 대문자로 바꿔 8자에서 멈춘다")
    func sanitizes() {
        #expect(InviteCode.sanitized(" ab-3x k9qz12 ") == "AB3XK9QZ")
        #expect(InviteCode.sanitized("가나다") == "")
    }

    @Test("서버 실패를 화면 사유와 분석 error_type으로 나눈다")
    func mapsFailures() {
        #expect(InviteRedeemFailure(.server(status: 404, code: "NOT_FOUND", requestId: nil)) == .notFound)
        #expect(InviteRedeemFailure(.server(status: 400, code: "BAD_REQUEST", requestId: nil)) == .notFound)
        #expect(InviteRedeemFailure(.server(status: 409, code: "INVITE_SELF_CODE", requestId: nil)) == .selfCode)
        #expect(
            InviteRedeemFailure(.server(status: 409, code: "INVITE_ALREADY_REDEEMED", requestId: nil))
                == .alreadyRedeemed
        )
        let withdrawn = InviteRedeemFailure(.server(status: 409, code: "INVITE_INVITER_WITHDRAWN", requestId: nil))
        #expect(withdrawn.analyticsErrorType == "server")
        #expect(InviteRedeemFailure(.network).analyticsErrorType == "network")
        #expect(InviteRedeemFailure.empty.analyticsErrorType == nil)
    }

    @Test("공유 문구는 보상과 코드, 웹 주소를 싣는다")
    @MainActor
    func shareText() {
        let content = InviteText.share(code: "AB3XK9QZ", reward: 2_000, url: URL(string: "https://manyak.app"))
        #expect(content.subject == "초대 코드 등록하고 2,000 이프 받기 🎁")
        #expect(content.message == "초대 코드 등록하고 2,000 이프 받기 🎁\n초대 코드: AB3XK9QZ\nhttps://manyak.app")
    }
}

@MainActor
@Suite("초대 안내 대기 저장소")
struct InviteOnboardingRepositoryTests {
    @Test("가입한 실행에서는 안내하지 않고 다음 실행부터 안내하며 닫으면 이번 실행과 다음 실행 모두 안내하지 않는다")
    func pendingAcrossRuns() async {
        let suites = makeSuites()
        let signupRun = InviteOnboardingRepository(suites: suites)
        await signupRun.markPending()
        #expect(!signupRun.isPending)

        let nextRun = InviteOnboardingRepository(suites: suites)
        nextRun.reload()
        #expect(nextRun.isPending)
        nextRun.acknowledge()
        #expect(!nextRun.isPending)
        nextRun.reload()
        #expect(!nextRun.isPending)

        let laterRun = InviteOnboardingRepository(suites: suites)
        laterRun.reload()
        #expect(!laterRun.isPending)
        #expect(laterRun.storeName == "my-invite-onboarding")
    }
}

@MainActor
@Suite("친구 초대 Store")
struct InviteStoreTests {
    private let requests = FakeInviteRequests()
    private let profiles = CountingProfileRefresh()
    private let analytics = AnalyticsLog()

    private func makeStore() -> (InviteStore, CollectedEffects<InviteEffect>) {
        let store = InviteStore(
            requests: requests,
            profiles: profiles,
            policy: StubPolicy(.sample),
            analytics: analytics,
            shareURL: URL(string: "https://manyak.app")
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("내 코드를 읽어 복사를 내보내고 공유 문구를 준비한다")
    func copiesAndShares() async {
        let (store, effects) = makeStore()
        #expect(store.shareContent == nil)
        #expect(await waitUntil { store.state.code == "AB3XK9QZ" })
        #expect(store.state.monthlyReward?.count == 2)
        #expect(
            store.shareContent
                == InviteText.share(code: "AB3XK9QZ", reward: 2_000, url: URL(string: "https://manyak.app"))
        )

        store.send(.copyTapped)
        store.send(.shareTapped)

        #expect(await waitUntil { analytics.names.contains("client_invite_shareButton_clicked") })
        // Effect는 따로 흐르는 스트림으로 모으므로 기록이 남은 뒤에도 아직 도착하지 않았을 수 있습니다.
        #expect(await waitUntil { effects.received == [.copy("AB3XK9QZ")] })
        #expect(analytics.names.contains("client_invite_copyButton_clicked"))
    }

    @Test("입력하고 곧바로 등록해도 마지막 입력을 보내고 성공하면 잔액을 다시 읽고 입력을 비운다")
    func redeemsLatestInput() async {
        let (store, effects) = makeStore()
        store.send(.codeChanged("ab3x"))
        store.send(.codeChanged("ab3xk9qz"))
        store.send(.submitCode)
        #expect(await waitUntil { requests.redemptions.waitingCount == 1 && store.state.redeem.isSubmitting })
        #expect(requests.redeemedCodes == ["AB3XK9QZ"])

        requests.redemptions.finish(.success(InviteRedemption(amount: 2_000)))

        #expect(await waitUntil { effects.received == [.redeemed(amount: 2_000)] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.redeem.code.isEmpty)
        #expect(await waitUntil { profiles.refreshCount == 1 })
        #expect(
            analytics.names.suffix(2) == ["client_invite_codeInput_submitted", "client_invite_codeInput_succeeded"]
        )
    }

    @Test("빈 입력은 요청하지 않고 서버 거절은 사유를 보이며 입력을 둔다")
    func showsFailures() async {
        let (store, _) = makeStore()
        store.send(.submitCode)
        #expect(await waitUntil { store.state.redeem.failure == .empty })
        #expect(requests.redeemedCodes.isEmpty)

        store.send(.codeChanged("AB3XK9QZ"))
        store.send(.submitCode)
        #expect(await waitUntil { requests.redemptions.waitingCount == 1 })
        requests.redemptions.finish(.failure(.server(status: 409, code: "INVITE_SELF_CODE", requestId: nil)))
        #expect(await waitUntil { store.state.redeem.failure == .selfCode && !store.state.redeem.isSubmitting })
        #expect(store.state.redeem.code == "AB3XK9QZ")
    }

    @Test("내 코드를 읽지 못하면 실패 자리를 두고 다시 시도가 다시 읽는다")
    func loadFailure() async {
        requests.setInfo(.failure(.network))
        let (store, _) = makeStore()
        #expect(await waitUntil { store.state.load == .failed })

        requests.setInfo(.success(InviteInfo(code: "AB3XK9QZ", monthlyRewardCount: nil, monthlyRewardLimit: nil)))
        store.send(.retry)
        #expect(await waitUntil { store.state.code == "AB3XK9QZ" })
        #expect(store.state.monthlyReward == nil)
    }
}

@MainActor
@Suite("초대 안내 시트 Store")
struct InviteOnboardingStoreTests {
    private let requests = FakeInviteRequests()
    private let record = FakeOnboardingRecord()
    private let analytics = AnalyticsLog()

    private func makeStore() -> (InviteOnboardingStore, CollectedEffects<InviteOnboardingEffect>) {
        let store = InviteOnboardingStore(
            redeemer: InviteRedeemController(
                api: requests,
                profiles: CountingProfileRefresh(),
                analytics: analytics,
                source: .onboarding
            ),
            onboarding: record,
            policy: StubPolicy(.sample),
            analytics: analytics
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("닫기는 닫힘을 기록하고 시트를 닫는다")
    func skipAcknowledges() async {
        let (store, effects) = makeStore()
        store.send(.skip)

        #expect(await waitUntil { effects.received == [.dismissed] })
        #expect(record.acknowledgeCount == 1)
        #expect(analytics.names == ["client_inviteOnboarding_shown", "client_inviteOnboarding_skipped"])
    }

    @Test("등록 중에는 입력과 닫기를 잠그고 성공하면 닫힘을 기록한 뒤 지급 결과를 알린다")
    func redeemLocksThenAcknowledges() async {
        let (store, effects) = makeStore()
        store.send(.codeChanged("AB3XK9QZ"))
        store.send(.submit)
        #expect(await waitUntil { requests.redemptions.waitingCount == 1 && store.state.isLocked })

        store.send(.skip)
        store.send(.codeChanged("ZZZZZZZZ"))
        store.send(.submit)
        #expect(await waitUntil { store.state.redeem.code == "AB3XK9QZ" })
        #expect(record.acknowledgeCount == 0)

        requests.redemptions.finish(.success(InviteRedemption(amount: 2_000)))
        #expect(await waitUntil { effects.received == [.redeemed(amount: 2_000)] })
        #expect(record.acknowledgeCount == 1)
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.isClosed)
        #expect(requests.redeemedCodes == ["AB3XK9QZ"])
    }

    @Test("등록이 실패하면 사유를 보이고 시트를 닫지 않는다")
    func failureKeepsSheet() async {
        let (store, effects) = makeStore()
        store.send(.codeChanged("AB3XK9QZ"))
        store.send(.submit)
        #expect(await waitUntil { requests.redemptions.waitingCount == 1 })
        requests.redemptions.finish(.failure(.server(status: 409, code: "INVITE_ALREADY_REDEEMED", requestId: nil)))

        #expect(await waitUntil { store.state.redeem.failure == .alreadyRedeemed && !store.state.isLocked })
        #expect(effects.received.isEmpty)
        #expect(record.acknowledgeCount == 0)
    }
}
