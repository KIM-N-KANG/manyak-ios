import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import Observation

public enum CreditChargeIntent: Sendable {
    /// 화면이 보였습니다. 처음 한 번만 회원 정보를 읽고, 위에 쌓은 화면에서 돌아온 것으로는 읽지 않습니다.
    case appeared
    /// 화면이 가려졌습니다. 가려진 동안의 포그라운드 복귀는 재조회 계기가 아닙니다.
    case disappeared
    /// 장면이 백그라운드로 갔습니다. 알림 센터처럼 `inactive`에만 머무는 전환은 보내지 않습니다.
    case enteredBackground
    /// 장면이 다시 활성이 됐습니다.
    case becameActive
    case selectTab(CreditChargeTab)
    /// 당겨서 새로고침입니다. 무료 충전 탭은 회원 정보만, 내역 탭은 회원 정보와 내역 첫 페이지를 다시 읽습니다.
    case pullToRefresh(CreditChargeTab)
    case claimAttendance
    /// 내역 첫 조회 실패 자리의 다시 시도입니다.
    case retryHistory
    /// 내역 목록 끝에 닿았습니다.
    case reachHistoryEnd
    /// 내역 다음 페이지 실패 뒤 목록 아래의 다시 시도입니다.
    case retryHistoryMore
    /// 구매 탭 상품 조회 실패 자리의 다시 시도입니다.
    case retryOffers
    /// 구매 탭 가격 버튼입니다. 결제 한 건이 진행 중이면 무시합니다.
    case purchase(productID: String)
}

public enum CreditChargeEvent: Sendable {
    case inputsChanged(CreditChargeInputs)
    /// `epoch`는 조회를 시작할 때까지 시작한 출석 요청 수입니다.
    case memberCreditRefreshed(MemberCredit, epoch: Int)
    case tabSelected(CreditChargeTab)
    case attendanceStarted(epoch: Int)
    /// 지급과 이미 출석은 성공입니다.
    case attendanceFinished(succeeded: Bool)
    case pullToRefreshFinished
    case history(CreditHistoryEvent)
    case offersLoaded(CreditOfferList)
    case purchaseProgressed(PurchaseProgress)
}

public enum CreditChargeEffect: Equatable, Sendable {
    case attendance(AttendanceOutcome)
    /// 당겨서 새로고침 실패입니다. 받아 둔 잔액과 내역은 그대로 둡니다.
    case refreshFailed
    case purchase(PurchaseNotice)
}

/// 충전 화면이 앱 수명 저장소에서 비추는 값입니다.
public struct CreditChargeInputs: Equatable, Sendable {
    var memberCredit: MemberCredit?
    var attendanceReward: Int?
}

public struct CreditChargeState: Equatable, Sendable {
    var selectedTab: CreditChargeTab
    var inputs: CreditChargeInputs
    var isClaimingAttendance = false
    /// 마지막으로 시작한 출석 요청의 번호입니다. 그 전에 시작한 조회의 늦은 응답은 출석 결과를 덮지 않습니다.
    var attendanceEpoch = 0
    /// 출석이 성공했지만 그 뒤 이 화면이 다시 읽은 회원 정보가 아직 없습니다. 그동안은 출석 완료로 봅니다.
    var hasUnconfirmedAttendance = false
    /// 끝난 당겨서 새로고침 수입니다. 화면이 새로고침 표시자를 언제 거둘지 이 값이 늘어난 것으로 압니다.
    var finishedPullToRefreshes = 0
    /// 화면을 떠나면 Store와 함께 사라지고 다시 들어오면 첫 페이지부터 읽습니다.
    var history = CreditHistoryState()
    /// 화면을 떠나면 Store와 함께 사라지고 다시 들어오면 다시 읽습니다.
    var offers = CreditOfferList.loading
    var purchase = PurchaseProgress.idle

    /// 받지 못했으면 `nil`이고 화면은 0 대신 자리표시를 둡니다.
    var balance: Int? {
        inputs.memberCredit?.balance
    }

    /// 정책을 받지 못했으면 `nil`이고 출석 제목의 수치 자리에 자리표시를 둡니다.
    var attendanceReward: Int? {
        inputs.attendanceReward
    }

    var attendanceButton: AttendanceButton {
        AttendanceButton(
            attendedToday: hasUnconfirmedAttendance ? true : inputs.memberCredit?.attendedToday,
            isClaiming: isClaimingAttendance
        )
    }

    /// `tab`에서 당긴 `count`번째 뒤의 새로고침이 끝났는지입니다. 내역 탭은 첫 페이지 응답까지 기다립니다.
    func hasFinishedPullToRefresh(after count: Int, on tab: CreditChargeTab) -> Bool {
        guard finishedPullToRefreshes > count else { return false }
        guard tab == .history, case .loaded(let list) = history.content else { return true }
        return !list.isRefreshing
    }
}

/// 이프 충전 화면의 Store입니다. 무료 충전과 내역 두 탭을 한 화면 상태로 듭니다.
///
/// 잔액과 출석 여부의 정본은 회원 정보 저장소이고 이 Store는 그 값을 비춥니다. 출석 지급액을 잔액에 더하지 않고
/// 회원 정보를 다시 읽습니다.
@MainActor
public final class CreditChargeStore: MviStore<
    CreditChargeIntent, CreditChargeEvent, CreditChargeState, CreditChargeEffect
>
{
    private enum Work: Hashable {
        case inputs
        case automaticRefresh
        case pullToRefresh
        case attendance
        case offers
        case purchase
    }

    private let members: any MemberCreditAccess
    private let policy: any CreditPolicyAccess
    private let attendance: any AttendanceClaimer
    private let historyController: CreditHistoryController
    private let refreshLimiter: MemberCreditRefreshLimiter
    private let analytics: any AnalyticsTracking
    private let purchases: CreditPurchases
    private var hasAppeared = false
    private var isVisible = false
    private var wentToBackground = false
    private var attendanceEpoch = 0

    public init(
        initialTab: CreditChargeTab,
        members: any MemberCreditAccess,
        policy: any CreditPolicyAccess,
        attendance: any AttendanceClaimer,
        transactions: any CreditTransactionReader,
        purchases: CreditPurchases,
        refreshLimiter: MemberCreditRefreshLimiter,
        analytics: any AnalyticsTracking
    ) {
        self.members = members
        self.policy = policy
        self.attendance = attendance
        historyController = CreditHistoryController(reader: transactions)
        self.refreshLimiter = refreshLimiter
        self.analytics = analytics
        self.purchases = purchases
        super.init(
            initialState: CreditChargeState(
                selectedTab: initialTab,
                inputs: CreditChargeInputs(
                    memberCredit: members.memberCredit,
                    attendanceReward: policy.policy?.attendanceReward
                )
            )
        )
    }

    public override func handle(_ intent: CreditChargeIntent) async {
        switch intent {
        case .appeared:
            isVisible = true
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.creditChargeViewed)
            observeInputs()
            refreshAutomatically(.firstLoad)
            // 처음 탭과 관계없이 미리 읽어 두어 다른 탭으로 옮기면 바로 내용이 보입니다.
            loadOffers()
            handleHistory(.load)
        case .disappeared:
            isVisible = false
        case .enteredBackground:
            wentToBackground = true
        case .becameActive:
            guard wentToBackground else { return }
            wentToBackground = false
            if isVisible {
                refreshAutomatically(.foreground)
            }
        case .selectTab(let tab):
            guard tab != state.selectedTab else { return }
            if let event = AnalyticsEvent.creditChargeTabSelected(tab) {
                analytics.track(event)
            }
            dispatch(.tabSelected(tab))
        case .pullToRefresh(let tab):
            pullToRefresh(tab)
        case .claimAttendance:
            claimAttendance()
        case .retryHistory, .reachHistoryEnd, .retryHistoryMore, .retryOffers, .purchase:
            handleList(intent)
        }
    }

    /// 탭 내용의 목록 조작입니다. 내역의 다시 시도와 이어 읽기, 구매의 상품 다시 읽기와 결제입니다.
    private func handleList(_ intent: CreditChargeIntent) {
        switch intent {
        case .retryHistory:
            handleHistory(.load)
        case .reachHistoryEnd:
            handleHistory(.reachEnd)
        case .retryHistoryMore:
            handleHistory(.retryMore)
        case .retryOffers:
            guard state.offers == .failed else { return }
            dispatch(.offersLoaded(.loading))
            loadOffers()
        case .purchase(let productID):
            purchase(productID)
        default:
            break
        }
    }

    public override nonisolated static func reduce(
        _ state: CreditChargeState,
        _ event: CreditChargeEvent
    )
        -> CreditChargeState
    {
        var state = state
        switch event {
        case .inputsChanged(let inputs):
            state.inputs = inputs
        case .memberCreditRefreshed(let credit, let epoch):
            guard epoch >= state.attendanceEpoch else { break }
            state.inputs.memberCredit = credit
            state.hasUnconfirmedAttendance = false
        case .tabSelected(let tab):
            state.selectedTab = tab
        case .attendanceStarted(let epoch):
            state.isClaimingAttendance = true
            state.attendanceEpoch = epoch
        case .attendanceFinished(let succeeded):
            state.isClaimingAttendance = false
            // 출석 뒤 다시 읽기가 실패해도 받은 보상을 안내한 버튼이 다시 눌리지 않게 합니다.
            if succeeded, state.inputs.memberCredit?.attendedToday != true {
                state.hasUnconfirmedAttendance = true
            }
        case .pullToRefreshFinished:
            state.finishedPullToRefreshes += 1
        case .history(let event):
            state.history = state.history.reduced(event)
        case .offersLoaded(let offers):
            state.offers = offers
        case .purchaseProgressed(let progress):
            state.purchase = progress
        }
        return state
    }

    /// 마이나 부족 시트가 회원 정보를 다시 읽어도 이 화면이 같은 값을 보이게 저장소를 관찰합니다.
    private func observeInputs() {
        let members = members
        let policy = policy
        let inputs = Observations {
            CreditChargeInputs(memberCredit: members.memberCredit, attendanceReward: policy.policy?.attendanceReward)
        }
        launch(Work.inputs) { output throws(CancellationError) in
            for await value in inputs {
                await output.send(.inputsChanged(value))
            }
        }
    }

    /// 이 화면의 자동 조회가 진행 중이거나 직전 성공 뒤 5초 안이면 보내지 않습니다.
    private func refreshAutomatically(_ trigger: MemberCreditRefreshTrigger) {
        guard refreshLimiter.shouldRefresh(trigger) else { return }
        let members = members
        let refreshLimiter = refreshLimiter
        let epoch = attendanceEpoch
        launch(Work.automaticRefresh) { output throws(CancellationError) in
            guard case .success(let credit) = try await members.refreshMemberCredit() else { return }
            await refreshLimiter.recordSuccess()
            await output.send(.memberCreditRefreshed(credit, epoch: epoch))
        }
    }

    /// 사용자가 직접 요청한 갱신이라 간격을 보지 않습니다.
    ///
    /// 내역 탭에서는 안내를 내역 첫 페이지 실패에만 냅니다. 한 번 당긴 데 안내가 두 번 겹치지 않고,
    /// 잔액은 실패해도 받아 둔 값이 남습니다.
    private func pullToRefresh(_ tab: CreditChargeTab) {
        let members = members
        let refreshLimiter = refreshLimiter
        let epoch = attendanceEpoch
        let announcesFailure = tab == .freeCharge
        launch(Work.pullToRefresh) { output throws(CancellationError) in
            switch try await members.refreshMemberCredit() {
            case .success(let credit):
                await refreshLimiter.recordSuccess()
                await output.send(.memberCreditRefreshed(credit, epoch: epoch))
            case .failure:
                if announcesFailure {
                    await output.emit(.refreshFailed)
                }
            }
            await output.send(.pullToRefreshFinished)
        }
        if tab == .history {
            handleHistory(.refresh)
        }
    }

    private func handleHistory(_ intent: CreditHistoryIntent) {
        historyController.handle(
            intent,
            state: state.history,
            store: self,
            event: { .history($0) },
            refreshFailed: .refreshFailed
        )
    }

    private func loadOffers() {
        let purchases = purchases
        launch(Work.offers) { output throws(CancellationError) in
            await output.send(.offersLoaded(try await purchases.offers()))
        }
    }

    /// 결제 시트를 띄우고, 결제를 마치면 서버 적립까지 기다립니다. 결제를 마친 것만으로 적립 완료를 안내하지 않습니다.
    ///
    /// 적립 요청은 앱 수명 작업이라 이 화면을 떠나도 끝까지 보냅니다. 그때 안내는 이 화면과 함께 사라집니다.
    private func purchase(_ productID: String) {
        guard !state.purchase.isBusy, case .loaded(let offers) = state.offers,
            let offer = offers.first(where: { $0.id == productID })
        else { return }
        let purchases = purchases
        let started = launch(Work.purchase) { output throws(CancellationError) in
            switch await purchases.pay(productID: productID) {
            case .cancelled:
                break
            case .pending:
                await output.emit(.purchase(.pending))
            case .failed:
                await output.emit(.purchase(.failed))
            case .purchased(let transaction):
                await output.send(.purchaseProgressed(.crediting(productID: productID)))
                switch await purchases.credit(transaction) {
                case .credited: await output.emit(.purchase(.credited(totalCredits: offer.product.totalCredits)))
                case .rejected: await output.emit(.purchase(.rejected))
                case .unconfirmed, .otherMember: await output.emit(.purchase(.unconfirmed))
                }
            }
            await output.send(.purchaseProgressed(.idle))
        }
        guard started else { return }
        // 잠금을 작업 안이 아니라 여기서 보내야 연타한 두 번째 누름이 잠긴 상태를 봅니다.
        dispatch(.purchaseProgressed(.paying(productID: productID)))
    }

    private func claimAttendance() {
        guard state.attendanceButton.isEnabled else { return }
        let members = members
        let attendance = attendance
        let refreshLimiter = refreshLimiter
        let epoch = attendanceEpoch + 1
        let started = launch(Work.attendance) { output throws(CancellationError) in
            let result = try await attendance.claimAttendance()
            await output.emit(.attendance(AttendanceOutcome(result)))
            let succeeded = (try? result.get()) != nil
            if succeeded, case .success(let credit) = try await members.refreshMemberCredit() {
                await refreshLimiter.recordSuccess()
                // 잠금을 풀기 전에 새 출석 여부를 반영해야 버튼이 한순간 "출석 하기"로 돌아가지 않습니다.
                await output.send(.memberCreditRefreshed(credit, epoch: epoch))
            }
            await output.send(.attendanceFinished(succeeded: succeeded))
        }
        guard started else { return }
        attendanceEpoch = epoch
        analytics.track(.creditChargeAttendanceButtonClicked)
        // 잠금을 작업 안이 아니라 여기서 보내야 빠른 응답의 잠금 해제보다 먼저 반영됩니다.
        dispatch(.attendanceStarted(epoch: epoch))
    }
}
