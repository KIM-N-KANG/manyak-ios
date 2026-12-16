import ManyakAuth
import ManyakCommon
import ManyakNavigation

/// 동의 시트가 부르는 가입 대기입니다. 테스트가 대역으로 바꿉니다.
protocol SignupConsenting: Sendable {
    var pendingSignup: PendingSignup? { get }
    func pendingSignups() -> AsyncStream<PendingSignup?>
    func completeSignup(consenting consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<Void>
    func cancelSignup()
}

extension SocialSignIn: SignupConsenting {}

public enum ConsentEffect: Equatable, Sendable {
    /// 가입 대기의 동의를 거절했습니다. 세션이 바뀌지 않아 루트는 이 알림으로만 압니다. 회원의 거절은 세션 종료로 나타납니다.
    case signupDeclined
}

public enum ConsentIntent: Sendable {
    /// 루트가 보였습니다. 세션과 가입 대기 관찰은 한 번만 시작합니다.
    case started
    case toggle(ConsentItem)
    /// 필수 항목과 선택 항목을 함께 켜고 끕니다. 선택 항목을 묻지 않는 재동의는 필수 항목만 바꿉니다.
    case toggleAll
    case toggleMarketing
    case submit
    case retry
    case openDocument(LegalDocument)
    case closeDocument
    /// 시트 위 X입니다. 시트를 닫는 길은 로그아웃뿐이라 바로 나가지 않고 로그아웃 확인을 띄웁니다.
    case requestSignOut
    case dismissSignOutConfirmation
    /// 시트의 로그아웃입니다. 가입 대기이면 가입을 취소하고 회원이면 세션을 끝냅니다.
    case signOut
    /// 루트가 선택 항목의 답을 알림 저장 경로에 넘겼습니다.
    case marketingAnswerConsumed
    /// 루트가 시트를 미루게 한 앞 화면을 걷었습니다. 미뤄 둔 시트가 있으면 이제 띄웁니다.
    case releaseSheet
}

/// 회원 동의를 확인하게 된 경로입니다. 확인 실패를 어디에 보일지가 다릅니다.
public enum ConsentOrigin: Sendable, Equatable {
    /// 저장 세션으로 시작했습니다. 실패는 시작 화면에 재시도만 둡니다.
    case restored
    /// 로그인 화면에서 로그인했습니다. 실패는 시트 안에 재시도와 로그아웃을 둡니다.
    case signedIn
}

public enum ConsentNotice: Sendable, Equatable {
    case retryable
    case versionMismatch
}

public enum ConsentEvent: Sendable {
    case targetCleared
    case signupRequired(PendingSignup)
    /// 새로 공개된 회원의 동의 확인을 시작했습니다. 시트를 닫고 확인이 끝날 때까지 아래 화면의 진행 표시를 둡니다.
    case checkStarted(ConsentOrigin)
    /// 시트나 시작 화면에 머문 채 다시 확인합니다.
    case refreshStarted
    case loaded(required: [RequiredConsent])
    case loadFailed
    case forbidden
    case toggled(ConsentItem)
    case allToggled
    case marketingToggled
    case submitStarted
    case submitFailed(ConsentNotice)
    /// 회원 동의를 기록했습니다. 재동의는 선택 항목을 묻지 않으므로 가입에서 들고 온 답만 남깁니다.
    case satisfied
    /// 가입이 끝나 회원이 공개됐습니다. 이어지는 회원 동의 확인이 선택 항목의 답을 들고 갑니다.
    /// 기존 회원의 재동의는 선택 항목을 묻지 않아 답이 없습니다.
    case signupCompleted(marketingAnswer: Bool?)
    case marketingAnswerConsumed
    case signOutConfirmationChanged(Bool)
    case signingOut
    case documentChanged(LegalDocument?)
    case sheetReleased
}

extension ConsentEvent {
    /// 대상의 확인 결과입니다. 로그아웃 뒤에 늦게 닿으면 버립니다.
    fileprivate var needsTarget: Bool {
        switch self {
        case .refreshStarted, .loaded, .loadFailed, .forbidden, .submitFailed, .satisfied: true
        default: false
        }
    }
}

/// 동의를 받는 대상입니다. 회원이면 회원 동의 API, 가입 대기이면 가입 완료 API로 받습니다.
enum ConsentTarget: Sendable, Equatable {
    /// 계정이 이미 있으면 동의 요구 버전이 오른 기존 회원의 재동의입니다.
    case signup(isExistingMember: Bool)
    case member(ConsentOrigin)

    /// 기존 회원의 재동의입니다. 가입과 다른 제목을 보이고 선택 항목인 광고성 알림 수신 동의를 묻지 않습니다.
    /// 시트가 광고 동의의 현재 값을 모르므로 물으면 이미 동의한 회원도 꺼진 항목을 보고 거절로 기록됩니다.
    var isReconsent: Bool {
        switch self {
        case .signup(let isExistingMember): isExistingMember
        case .member: true
        }
    }
}

enum ConsentPhase: Sendable, Equatable {
    /// 대상이 없거나 확인 중입니다. 완료로 보지 않습니다.
    case checking
    case required
    case satisfied
    case loadFailed
    case forbidden
}

/// 앱 루트 수명의 동의 상태입니다. 프로세스를 새로 시작하면 처음부터 다시 판정합니다.
public struct ConsentState: Equatable, Sendable {
    var target: ConsentTarget?
    var phase: ConsentPhase = .checking
    var required: [RequiredConsent] = []
    var checked: Set<ConsentItem> = []
    /// 선택 항목인 광고성 알림 수신 동의입니다. 체크만 받고 저장은 알림 기능이 합니다.
    var marketingOptIn = false
    /// 동의를 마친 시점의 선택 항목 값입니다. 루트가 알림 권한 응답 뒤 알림 저장 경로에 넘기고 비웁니다.
    /// 가입은 완료 응답이 회원 확인 결과보다 늦게 닿을 수 있어 `isSatisfied` 뒤에 채워질 수 있습니다.
    public internal(set) var marketingAnswer: Bool?
    var isSubmitting = false
    var isRefreshing = false
    var isSigningOut = false
    var isSignOutConfirmationPresented = false
    var notice: ConsentNotice?
    var viewingDocument: LegalDocument?
    /// 시트가 필요해도 띄우지 않고 루트가 풀 때까지 미룹니다. 확인 요청은 미루지 않습니다. 대상이 바뀌어도 유지합니다.
    var isSheetHeld = false

    /// 서버가 필수 항목 전체의 완료를 확인했습니다. 루트는 `MemberConsent`와 함께 이 값을 보고 회원 화면을 만듭니다.
    public var isSatisfied: Bool {
        phase == .satisfied
    }

    /// 로그인 화면이나 시작 화면 위에 동의 시트가 필요합니다. 미뤄 둔 동안에도 참이라 루트는 이 값으로 앞 화면을 걷습니다.
    public var needsSheet: Bool {
        switch phase {
        case .required, .forbidden: target != nil
        case .loadFailed: target == .member(.signedIn)
        case .checking, .satisfied: false
        }
    }

    /// 동의 시트를 지금 띄웁니다.
    public var isSheetPresented: Bool {
        needsSheet && !isSheetHeld
    }

    /// 저장 세션의 확인이 실패했습니다. 시작 화면이 실패 자리에 재시도만 둡니다.
    public var showsStartFailure: Bool {
        phase == .loadFailed && target == .member(.restored)
    }

    var isEveryRequiredChecked: Bool {
        !required.isEmpty && required.allSatisfy { checked.contains($0.item) }
    }

    var isReconsent: Bool {
        target?.isReconsent ?? false
    }

    /// 선택 항목인 광고성 알림 수신 동의를 묻습니다. 신규 가입에서만 묻습니다.
    var asksMarketing: Bool {
        target != nil && !isReconsent
    }

    /// 필수 항목이 없으면 선택 항목만으로 정합니다. 전체 동의가 선택 항목을 끌 수 있어야 합니다.
    var isAllChecked: Bool {
        required.allSatisfy { checked.contains($0.item) } && (marketingOptIn || !asksMarketing)
    }

    var isLocked: Bool {
        isSubmitting || isRefreshing || isSigningOut
    }
}

/// 필수 동의를 받는 Store입니다. 앱 조립 객체가 하나만 만들어 루트가 로그인 화면과 시작 화면 위에 시트로 붙입니다.
///
/// 완료 판정은 서버 기록 하나이고 시트를 보였다는 사실을 남기지 않습니다. 앱 수명이라 로그아웃 뒤 다른 회원이 로그인해도
/// 살아 있으므로 세션 상태를 보고 회원이 될 때마다 다시 판정하고, 대상이 없어지면 이전 회원의 체크를 비웁니다.
@MainActor
public final class ConsentStore: MviStore<ConsentIntent, ConsentEvent, ConsentState, ConsentEffect> {
    private enum Work: Hashable {
        case observe
        case load
        case submit
        case signOut
    }

    private let records: any ConsentRecords
    private let signups: any SignupConsenting
    private let sessionStates: @Sendable () async -> AsyncStream<SessionState>
    private let signOut: @Sendable () async -> Void

    /// `signOut`은 회원의 로그아웃입니다. 세션 종료 조정자에 넘기고 끝나기를 기다리며, 화면 이동은 루트가 세션 상태로 합니다.
    /// `holdsSheet`이면 루트가 `releaseSheet`을 보낼 때까지 시트를 띄우지 않습니다.
    public convenience init(
        consents: MemberConsentRepository,
        signIn: SocialSignIn,
        gate: SessionGate,
        holdsSheet: Bool,
        signOut: @escaping @Sendable () async -> Void
    ) {
        self.init(
            records: consents,
            signups: signIn,
            sessionStates: { await gate.states() },
            holdsSheet: holdsSheet,
            signOut: signOut
        )
    }

    init(
        records: any ConsentRecords,
        signups: any SignupConsenting,
        sessionStates: @escaping @Sendable () async -> AsyncStream<SessionState>,
        holdsSheet: Bool = false,
        signOut: @escaping @Sendable () async -> Void
    ) {
        self.records = records
        self.signups = signups
        self.sessionStates = sessionStates
        self.signOut = signOut
        super.init(initialState: ConsentState(isSheetHeld: holdsSheet))
    }

    public override func handle(_ intent: ConsentIntent) async {
        switch intent {
        case .started:
            observe()
        // 체크는 앞 토글이 반영된 `state`에서 바꿔야 연속 탭이 서로를 덮어쓰지 않으므로 `reduce`가 정합니다.
        case .toggle(let item):
            dispatch(.toggled(item))
        case .toggleAll:
            dispatch(.allToggled)
        case .toggleMarketing:
            dispatch(.marketingToggled)
        // 아래는 `state`로 보낼 내용이나 잠금을 정하므로 앞 Intent가 보낸 체크와 잠금이 반영된 뒤에 판단합니다.
        // 반영 전 `state`를 보면 방금 끈 항목을 동의로 보내거나 진행 중인 가입을 취소합니다.
        case .submit:
            await awaitDispatchedEvents()
            submit()
        case .retry:
            await awaitDispatchedEvents()
            guard state.phase == .loadFailed, !state.isLocked else { return }
            dispatch(.refreshStarted)
            startLoad()
        case .openDocument(let document):
            await awaitDispatchedEvents()
            guard !state.isLocked else { return }
            dispatch(.documentChanged(document))
        case .closeDocument:
            dispatch(.documentChanged(nil))
        case .requestSignOut, .dismissSignOutConfirmation, .signOut:
            await handleSignOut(intent)
        case .marketingAnswerConsumed:
            dispatch(.marketingAnswerConsumed)
        case .releaseSheet:
            dispatch(.sheetReleased)
        }
    }

    private func handleSignOut(_ intent: ConsentIntent) async {
        switch intent {
        case .requestSignOut:
            await awaitDispatchedEvents()
            guard !state.isLocked else { return }
            dispatch(.signOutConfirmationChanged(true))
        case .dismissSignOutConfirmation:
            dispatch(.signOutConfirmationChanged(false))
        case .signOut:
            await awaitDispatchedEvents()
            dispatch(.signOutConfirmationChanged(false))
            abandon()
        default:
            break
        }
    }

    public override nonisolated static func reduce(_ state: ConsentState, _ event: ConsentEvent) -> ConsentState {
        if case .sheetReleased = event {
            var state = state
            state.isSheetHeld = false
            return state
        }
        // 대상이 바뀌면 상태를 새로 만들지만 시트를 미루는지는 대상과 관계없는 루트의 사정이라 이어 갑니다.
        var next = reduceTarget(state, event)
        next.isSheetHeld = state.isSheetHeld
        return next
    }

    private nonisolated static func reduceTarget(_ state: ConsentState, _ event: ConsentEvent) -> ConsentState {
        var state = state
        if state.target == nil, event.needsTarget {
            return state
        }
        switch event {
        case .targetCleared:
            // 가입 완료 중의 대기 해제는 회원 공개보다 먼저 닿을 수 있어 선택 항목의 답을 가입 취소로 보고 지우지 않습니다.
            if case .signup = state.target {
                return ConsentState(marketingAnswer: state.marketingAnswer)
            }
            return ConsentState()
        case .signupRequired(let signup):
            return ConsentState(
                target: .signup(isExistingMember: signup.isExistingMember),
                phase: .required,
                required: signup.required
            )
        case .checkStarted(let origin):
            // 가입 완료 응답보다 회원 공개가 먼저 닿으므로 선택 항목의 답은 남겨 둡니다.
            return ConsentState(target: .member(origin), marketingAnswer: state.marketingAnswer)
        case .refreshStarted:
            state.isRefreshing = true
        case .loaded(let required):
            // 필요한 항목이 바뀌었을 수 있어 체크는 항상 새로 받습니다. 안내는 다음 제출이 지웁니다.
            state.phase = required.isEmpty ? .satisfied : .required
            state.required = required
            state.checked = []
            state.marketingOptIn = false
            state.isSubmitting = false
            state.isRefreshing = false
            // 시트가 내려간 뒤 다시 뜰 때 앞의 로그아웃 확인이 저절로 열리지 않게 합니다.
            state.isSignOutConfirmationPresented = false
        case .loadFailed:
            state.phase = .loadFailed
            state.required = []
            state.notice = nil
            state.isSubmitting = false
            state.isRefreshing = false
        case .forbidden:
            return ConsentState(target: state.target, phase: .forbidden)
        case .satisfied:
            return ConsentState(target: state.target, phase: .satisfied, marketingAnswer: state.marketingAnswer)
        default:
            return reduceInput(state, event)
        }
        return state
    }

    private nonisolated static func reduceInput(_ state: ConsentState, _ event: ConsentEvent) -> ConsentState {
        var state = state
        switch event {
        case .toggled, .allToggled, .marketingToggled:
            return reduceChecks(state, event)
        case .submitStarted:
            state.isSubmitting = true
            state.notice = nil
        case .submitFailed(let notice):
            state.isSubmitting = false
            state.notice = notice
        case .signupCompleted(let answer):
            // 회원 동의 확인 결과보다 늦게 와도 잠금을 풉니다.
            state.marketingAnswer = answer
            state.isSubmitting = false
        case .marketingAnswerConsumed:
            state.marketingAnswer = nil
        case .signOutConfirmationChanged(let isPresented):
            state.isSignOutConfirmationPresented = isPresented
        case .signingOut:
            state.isSigningOut = true
        case .documentChanged(let document):
            state.viewingDocument = document
        default:
            break
        }
        return state
    }

    /// 제출, 재확인과 로그아웃 중에는 체크를 바꾸지 않습니다. 대상이 사라진 뒤 늦게 닿은 토글도 버립니다.
    private nonisolated static func reduceChecks(_ state: ConsentState, _ event: ConsentEvent) -> ConsentState {
        guard state.target != nil, state.phase == .required, !state.isLocked else { return state }
        var state = state
        switch event {
        case .toggled(let item):
            if state.checked.remove(item) == nil {
                state.checked.insert(item)
            }
        case .allToggled:
            let turnOn = !state.isAllChecked
            state.checked = turnOn ? Set(state.required.map(\.item)) : []
            state.marketingOptIn = turnOn && state.asksMarketing
        case .marketingToggled:
            if state.asksMarketing {
                state.marketingOptIn.toggle()
            }
        default:
            break
        }
        return state
    }

    private func observe() {
        let sessionStates = sessionStates
        let signups = signups
        launch(Work.observe) { [weak self] _ throws(CancellationError) in
            let (inputs, continuation) = AsyncStream.makeStream(of: ConsentSubjects.Input.self)
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    for await session in await sessionStates() {
                        continuation.yield(.session(session))
                    }
                }
                group.addTask {
                    for await signup in signups.pendingSignups() {
                        continuation.yield(.signup(signup))
                    }
                }
                var subjects = ConsentSubjects()
                // 확인을 기다리지 않고 다음 입력을 받습니다. 기다리면 그 사이의 로그아웃과 재로그인이 접혀 새 회원을 판정하지 못합니다.
                for await input in inputs {
                    guard let subject = subjects.update(input) else { continue }
                    await self?.subjectChanged(subject)
                }
                group.cancelAll()
            }
        }
    }

    private func subjectChanged(_ subject: ConsentSubjects.Subject) {
        switch subject {
        case .none:
            // 회원의 기록은 멈춰 늦은 결과가 다음 회원의 시트에 닿지 않게 합니다. 가입 완료는 멈추지 않습니다.
            // 두 흐름의 도착 순서가 보장되지 않아 가입 완료 중에 대기 해제가 회원 공개보다 먼저 닿을 수 있습니다.
            if case .member = state.target {
                cancel(Work.submit)
            }
            cancel(Work.load)
            dispatch(.targetCleared)
        case .signup(let signup):
            cancel(Work.load)
            dispatch(.signupRequired(signup))
        case .member(let origin):
            // 가입 완료 제출은 회원 공개 뒤에 끝나므로 취소하지 않습니다.
            dispatch(.checkStarted(origin))
            startLoad()
        }
    }

    private func startLoad() {
        let records = records
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            await output.send(Self.loadEvent(try await records.fetch()))
        }
    }

    private nonisolated static func loadEvent(_ result: DomainResult<ConsentStatus>) -> ConsentEvent {
        switch result {
        case .success(let status): .loaded(required: status.required)
        case .failure(.accountSuspended): .forbidden
        case .failure: .loadFailed
        }
    }

    private func submit() {
        guard !state.isLocked, state.isEveryRequiredChecked, let target = state.target else { return }
        let consents = state.required
        let marketingAnswer = state.asksMarketing ? state.marketingOptIn : nil
        let records = records
        let signups = signups
        let started = launch(Work.submit) { output throws(CancellationError) in
            switch target {
            case .signup:
                switch try await signups.completeSignup(consenting: consents) {
                case .success:
                    await output.send(.signupCompleted(marketingAnswer: marketingAnswer))
                case .failure:
                    // 만료와 약관 갱신은 대기를 지우고 로그인 화면에 안내를 남기므로 시트는 대상이 없어져 닫힙니다.
                    if signups.pendingSignup != nil {
                        await output.send(.submitFailed(.retryable))
                    }
                }
            case .member:
                for event in try await Self.recordEvents(consents, records: records) {
                    await output.send(event)
                }
            }
        }
        if started {
            dispatch(.submitStarted)
        }
    }

    private nonisolated static func recordEvents(
        _ consents: [RequiredConsent],
        records: any ConsentRecords
    ) async throws(CancellationError) -> [ConsentEvent] {
        switch try await records.record(consents) {
        case .success(let status) where status.isSatisfied:
            return [.satisfied]
        case .success(let status):
            // 기록은 됐지만 다른 항목의 요구 버전이 바뀌었습니다. 같은 시트에서 다시 받습니다.
            return [.submitFailed(.versionMismatch), .loaded(required: status.required)]
        case .failure(.accountSuspended):
            return [.forbidden]
        case .failure(let error) where error.isConsentVersionMismatch:
            // 최신 요구를 다시 받아 체크를 비웁니다. 버전만 바꿔 자동으로 다시 보내지 않습니다.
            return [.submitFailed(.versionMismatch), .refreshStarted, loadEvent(try await records.fetch())]
        case .failure:
            return [.submitFailed(.retryable)]
        }
    }

    private func abandon() {
        guard !state.isLocked else { return }
        switch state.target {
        case .signup:
            signups.cancelSignup()
            emit(.signupDeclined)
        case .member:
            let signOut = signOut
            guard launch(Work.signOut, operation: { _ throws(CancellationError) in await signOut() }) else { return }
            dispatch(.signingOut)
        case nil:
            break
        }
    }
}

/// 세션 상태와 가입 대기를 합쳐 동의 대상을 정합니다. 같은 대상이 다시 오면 알리지 않습니다.
struct ConsentSubjects {
    enum Input: Sendable {
        case session(SessionState)
        case signup(PendingSignup?)
    }

    enum Subject: Sendable, Equatable {
        case none
        case signup(PendingSignup)
        case member(ConsentOrigin)
    }

    private var session: SessionState = .pending
    private var signup: PendingSignup?
    /// 회원이 되기 직전의 세션 상태입니다. 로그인 화면에서 왔으면 새 로그인입니다.
    private var lastNonMember: SessionState = .pending
    private var subject: Subject = .none

    /// 대상이 바뀌었으면 새 대상입니다.
    mutating func update(_ input: Input) -> Subject? {
        switch input {
        case .session(let newSession):
            if newSession != .member {
                lastNonMember = newSession
            }
            session = newSession
        case .signup(let newSignup):
            signup = newSignup
        }
        let next: Subject
        switch session {
        case .member:
            if case .guest = lastNonMember {
                next = .member(.signedIn)
            } else {
                next = .member(.restored)
            }
        case .guest:
            next = signup.map(Subject.signup) ?? .none
        case .pending, .cleanupFailed:
            next = .none
        }
        guard next != subject else { return nil }
        subject = next
        return next
    }
}
