import Foundation

/// 이프 부족 시트가 그리는 상태입니다. 소비 화면 Store의 State가 이 값을 가지고 `reduced(_:)`로만 바꿉니다.
public struct CreditShortageState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case claimingAttendance
        /// 충전으로 떠나기 전 입력 보관이나 초안 저장을 기다리는 중입니다.
        case charging
    }

    public struct Sheet: Equatable, Sendable {
        /// 회원 정보를 모르면 `nil`이고 출석 버튼을 숨깁니다.
        public fileprivate(set) var attendedToday: Bool?
        public fileprivate(set) var phase = Phase.idle

        /// 오늘 출석하지 않은 것을 알 때만 출석 버튼을 보입니다.
        public var showsAttendance: Bool {
            attendedToday == false
        }

        /// 처리 중에는 세 버튼, 끌어내리기와 바깥 탭을 잠급니다.
        public var isBusy: Bool {
            phase != .idle
        }
    }

    /// `nil`이면 닫혀 있습니다.
    public private(set) var sheet: Sheet?

    public init() {}

    public var isPresented: Bool {
        sheet != nil
    }

    /// 순수 함수입니다. 소비 화면 Store의 `reduce`에서 부릅니다.
    public func reduced(_ event: CreditShortageEvent) -> CreditShortageState {
        var next = self
        switch event {
        case .opened(let attendedToday):
            if sheet == nil {
                next.sheet = Sheet(attendedToday: attendedToday)
            }
        case .memberCreditRefreshed(let attendedToday):
            // 요청 중인 출석 버튼이 응답 전에 사라지지 않게 출석 요청 중에는 바꾸지 않습니다.
            if sheet?.phase != .claimingAttendance {
                next.sheet?.attendedToday = attendedToday
            }
        case .closed:
            if sheet?.isBusy == false {
                next.sheet = nil
            }
        case .dismissedForExternalEntry:
            next.sheet = nil
        case .attendanceStarted:
            next.sheet?.phase = .claimingAttendance
        case .attendanceFinished(let succeeded):
            // 보상을 받았거나 이미 출석했으면 오늘 출석이 끝난 것이라 닫습니다.
            next.sheet = succeeded ? nil : sheet.map { Sheet(attendedToday: $0.attendedToday) }
        case .chargeStarted:
            next.sheet?.phase = .charging
        case .chargeFinished(let left):
            next.sheet = left ? nil : sheet.map { Sheet(attendedToday: $0.attendedToday) }
        }
        return next
    }
}

/// 부족 시트에서 올라오는 사용자 동작입니다. 소비 화면 Store의 Intent가 감싸 나릅니다.
public enum CreditShortageIntent: Equatable, Sendable {
    /// 선검사나 서버의 잔액 부족 판정을 받은 소비 Store가 보냅니다.
    case open
    case close
    case claimAttendance
    case charge
    /// 외부 진입이 화면 위 시트를 닫을 때 소비 화면 Store가 보냅니다. 처리 중이어도 닫습니다.
    case dismissForExternalEntry
}

/// 부족 상태 전이의 입력입니다. 소비 화면 Store의 Event가 감싸 나릅니다.
public enum CreditShortageEvent: Equatable, Sendable {
    case opened(attendedToday: Bool?)
    case memberCreditRefreshed(attendedToday: Bool)
    case closed
    case dismissedForExternalEntry
    case attendanceStarted
    case attendanceFinished(succeeded: Bool)
    case chargeStarted
    case chargeFinished(left: Bool)
}

/// 출석 요청의 결과 안내입니다. 소비 Store가 자기 Effect로 감싸 토스트로 보입니다.
public enum AttendanceOutcome: Equatable, Sendable {
    case rewarded(amount: Int)
    case alreadyAttended
    case failed

    public init(_ result: DomainResult<AttendanceResult>) {
        switch result {
        case .success(.rewarded(let amount)): self = .rewarded(amount: amount)
        case .success(.alreadyAttended): self = .alreadyAttended
        case .failure: self = .failed
        }
    }

    public var message: String {
        switch self {
        case .rewarded(let amount):
            String(format: String(localized: "credit_attendance_rewarded", bundle: .module), amount)
        case .alreadyAttended:
            String(localized: "credit_attendance_already", bundle: .module)
        case .failed:
            String(localized: "credit_attendance_failed", bundle: .module)
        }
    }
}

/// 이프 부족 시트의 절차입니다. 채팅방과 간편 제작이 화면마다 되풀이하지 않고 이 타입을 씁니다.
///
/// 부족 상태의 정본은 소비 화면 Store의 State라 이 타입은 상태를 들지 않습니다.
/// 선검사와 부족 안내, 출석과 충전 버튼의 분석 이벤트는 동작을 아는 소비 Store가 보냅니다.
@MainActor
public struct CreditShortageController<Event: Sendable, Effect: Sendable> {
    /// 충전으로 떠나는 소비 Store의 절차입니다. 이동 Effect를 냈으면 `true`, 떠나지 못하면 `false`입니다.
    public typealias Leave = @Sendable (MviOutput<Event, Effect>) async throws(CancellationError) -> Bool

    private let attendance: any AttendanceClaimer
    private let members: any MemberCreditAccess
    private let event: @Sendable (CreditShortageEvent) -> Event
    private let effect: @Sendable (AttendanceOutcome) -> Effect

    /// - Parameters:
    ///   - event: 부족 Event를 소비 Store의 Event로 감쌉니다.
    ///   - effect: 출석 결과 안내를 소비 Store의 Effect로 감쌉니다.
    public init(
        attendance: any AttendanceClaimer,
        members: any MemberCreditAccess,
        event: @escaping @Sendable (CreditShortageEvent) -> Event,
        effect: @escaping @Sendable (AttendanceOutcome) -> Effect
    ) {
        self.attendance = attendance
        self.members = members
        self.event = event
        self.effect = effect
    }

    /// 소비 화면 Store의 `handle(_:)`에서 부릅니다.
    ///
    /// - Parameter leave: 충전 버튼을 눌렀을 때 실행합니다. 채팅은 입력을 보관하고 이동 Effect를 낸 뒤 `true`,
    ///   간편 제작은 초안 저장이 성공했을 때만 이동 Effect를 내고 `true`를 돌려줍니다.
    public func handle<Intent: Sendable, State>(
        _ intent: CreditShortageIntent,
        state: CreditShortageState,
        store: MviStore<Intent, Event, State, Effect>,
        leave: @escaping Leave
    ) {
        switch intent {
        case .open:
            guard !state.isPresented else { return }
            store.dispatch(event(.opened(attendedToday: members.memberCredit?.attendedToday)))
            // 화면이 가진 잔액과 출석 여부가 서버와 어긋났을 수 있어 열 때마다 다시 읽습니다.
            store.launch(RefreshTask()) { [members, event] output throws(CancellationError) in
                guard case .success(let credit) = try await members.refreshMemberCredit() else { return }
                await output.send(event(.memberCreditRefreshed(attendedToday: credit.attendedToday)))
            }
        case .close:
            store.dispatch(event(.closed))
        case .dismissForExternalEntry:
            // 떠나는 중이면 이동 Effect가 외부 진입 뒤에 나가지 않게 취소합니다. 출석 요청은 끝까지 보내고 결과를 안내합니다.
            // 충전 시작 Event가 아직 반영되지 않았을 수 있어 state가 아니라 충전 작업을 취소합니다.
            store.cancel(ChargeTask())
            store.dispatch(event(.dismissedForExternalEntry))
        case .claimAttendance:
            guard let sheet = state.sheet, sheet.showsAttendance, !sheet.isBusy else { return }
            claimAttendance(store: store)
        case .charge:
            // 앞 Intent의 잠금이 아직 반영되지 않았을 수 있어 출석과 충전은 서로의 작업이 실행 중인지 확인해 겹치지 않게 합니다.
            guard let sheet = state.sheet, !sheet.isBusy, !store.isRunning(AttendanceTask()) else { return }
            let started = store.launch(ChargeTask()) { [event] output throws(CancellationError) in
                let left = try await leave(output)
                await output.send(event(.chargeFinished(left: left)))
            }
            guard started else { return }
            store.dispatch(event(.chargeStarted))
        }
    }

    private func claimAttendance<Intent: Sendable, State>(store: MviStore<Intent, Event, State, Effect>) {
        guard !store.isRunning(ChargeTask()) else { return }
        let started = store.launch(AttendanceTask()) {
            [attendance, members, event, effect] output throws(CancellationError) in
            let result = try await attendance.claimAttendance()
            let succeeded = (try? result.get()) != nil
            await output.send(event(.attendanceFinished(succeeded: succeeded)))
            await output.emit(effect(AttendanceOutcome(result)))
            if succeeded {
                // 회원 정보는 앱 수명 저장소가 갖습니다. 이 작업 키를 잡고 기다리면 다시 연 시트의 충전이 막힙니다.
                Task { _ = try? await members.refreshMemberCredit() }
            }
        }
        guard started else { return }
        // 잠금을 작업 안이 아니라 여기서 보내야 뒤따르는 닫기 Event보다 먼저 반영됩니다.
        store.dispatch(event(.attendanceStarted))
    }

    private struct RefreshTask: Hashable, Sendable {}
    private struct AttendanceTask: Hashable, Sendable {}
    private struct ChargeTask: Hashable, Sendable {}
}
