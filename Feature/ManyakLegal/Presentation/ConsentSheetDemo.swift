#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakAuth
    import ManyakCommon
    import ManyakDesignSystem
    import SwiftUI
    import Synchronization

    /// 동의 시트 확인용 화면입니다. `base` 위에 시트를 붙여 확인합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `base`는 앱 루트처럼 시트가 떠 있는지를 받아 그립니다. `splash`는 콜드 스타트 시나리오에서만 `base` 위를 덮고,
    /// 앱 루트처럼 시트가 필요해지면 걷을 수 있다는 값을 받아 다 걷힌 뒤 완료를 알립니다.
    ///
    /// 요청은 보내지 않고 정한 결과를 돌려줍니다. 실행 인자 `-consentScenario <이름>`으로 캡처할 상태까지 자동으로 진행합니다.
    /// 이름은 `Scenario`의 원시 값이고 없으면 가입 대기입니다.
    public struct ConsentSheetDemo<Base: View, Splash: View>: View {
        @Environment(\.manyakTheme) private var theme
        @State private var model = DemoModel()
        @State private var isSheetOnScreen = false
        @State private var isSplashFinished = false
        private let base: (_ isUnderSheet: Bool) -> Base
        private let splash: (_ isReady: Bool, _ onFinished: @escaping @MainActor () -> Void) -> Splash

        public init(
            @ViewBuilder base: @escaping (_ isUnderSheet: Bool) -> Base,
            @ViewBuilder splash: @escaping (_ isReady: Bool, _ onFinished: @escaping @MainActor () -> Void) -> Splash
        ) {
            self.base = base
            self.splash = splash
        }

        public var body: some View {
            ZStack {
                content
                if model.holdsSheet, !isSplashFinished {
                    splash(model.store.state.needsSheet || model.store.state.showsStartFailure) {
                        isSplashFinished = true
                        model.store.send(.releaseSheet)
                    }
                }
            }
            .consentSheet(model.store, links: model.links, analytics: DemoAnalytics(), isOnScreen: $isSheetOnScreen)
            .task {
                await model.run()
            }
        }

        private var content: some View {
            base(isSheetOnScreen)
                .overlay {
                    // 시작 화면은 루트 작업이 만듭니다. 실패 자리만 화면 바탕 위에 둡니다.
                    if model.store.state.showsStartFailure {
                        ConsentStartFailureView(store: model.store)
                            .padding(.horizontal, theme.spacing.gutter)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(theme.colors.surface)
                    }
                }
        }
    }

    enum Scenario: String {
        case signup
        /// 전체 동의를 켭니다.
        case checked
        /// 가입 완료를 기다리는 중입니다.
        case submitting
        /// 가입 완료가 일시 실패해 안내가 보입니다.
        case notice
        /// 로그인한 회원에게 처리방침 재동의가 필요합니다.
        case reconsent
        /// 이용약관 요구 버전이 오른 기존 회원이 로그인해 가입 대기로 재동의합니다. 전체 동의를 켭니다.
        case existingMemberSignIn
        case signedInFailure
        /// 저장 세션의 확인이 실패해 시작 화면 자리에 재시도만 둡니다.
        case restoredFailure
        case forbidden
        /// 이용약관을 체크한 뒤 전문을 엽니다.
        case document
        /// 로그인 화면을 보인 뒤 가입 대기 시트를 열고, 로그아웃 확인을 띄웠다가 확인해 대기를 버리고 시트를 닫습니다.
        /// 시트가 올라오고 내려가는 전환을 녹화합니다.
        case roundTrip
        /// 시트 위 X를 눌러 로그아웃 확인을 띄웁니다.
        case signOutConfirmation
        /// 저장 세션의 콜드 스타트에서 재동의가 필요하고 확인이 스플래시보다 빨리 끝납니다. 시트는 스플래시가 걷힌 뒤 뜹니다.
        case coldStart
    }

    @MainActor
    @Observable
    final class DemoModel {
        let store: ConsentStore
        let links =
            LegalDocumentLinks(infoDictionary: Bundle.main.infoDictionary ?? [:])
            ?? LegalDocumentLinks(webBase: URL(filePath: "/"))
        private let session: DemoFeed<SessionState>
        private let signups: DemoSignups
        private let records: DemoRecords
        private let scenario: Scenario?

        /// 앱 조립 객체처럼 시트를 미루고 스플래시가 걷힐 때 풉니다.
        var holdsSheet: Bool {
            scenario == .coldStart
        }

        init() {
            let session = DemoFeed<SessionState>(.pending)
            let signups = DemoSignups()
            let records = DemoRecords()
            let scenario = Scenario(rawValue: UserDefaults.standard.string(forKey: "consentScenario") ?? "")
            self.scenario = scenario
            self.session = session
            self.signups = signups
            self.records = records
            store = ConsentStore(
                records: records,
                signups: signups,
                sessionStates: { session.values },
                holdsSheet: scenario == .coldStart,
                signOut: {}
            )
        }

        func run() async {
            store.send(.started)
            let scenario = scenario ?? .signup
            switch scenario {
            case .signup, .checked, .submitting, .notice, .document, .roundTrip, .signOutConfirmation:
                signups.completion = scenario == .notice ? .failure(.network) : nil
                session.send(.guest(notice: nil))
                if scenario == .roundTrip {
                    try? await Task.sleep(for: .seconds(2))
                }
                signups.publish(PendingSignup(required: Self.signupRequired))
            case .existingMemberSignIn:
                session.send(.guest(notice: nil))
                signups.publish(
                    PendingSignup(required: [RequiredConsent(item: .terms, version: "v1.5")], isExistingMember: true)
                )
            case .coldStart:
                records.result = .success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.9")]))
                session.send(.member)
            case .reconsent, .signedInFailure, .forbidden:
                records.result =
                    switch scenario {
                    case .reconsent:
                        .success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.9")]))
                    case .forbidden: .failure(.accountSuspended)
                    default: .failure(.network)
                    }
                session.send(.guest(notice: nil))
                session.send(.member)
            case .restoredFailure:
                records.result = .failure(.network)
                session.send(.member)
            }
            try? await Task.sleep(for: .milliseconds(800))
            switch scenario {
            case .checked, .submitting, .notice, .existingMemberSignIn:
                store.send(.toggleAll)
                if scenario == .submitting || scenario == .notice {
                    store.send(.submit)
                }
            case .document:
                store.send(.toggle(.terms))
                store.send(.openDocument(.terms))
            case .signOutConfirmation:
                store.send(.requestSignOut)
            case .roundTrip:
                try? await Task.sleep(for: .seconds(1))
                store.send(.requestSignOut)
                try? await Task.sleep(for: .seconds(1.5))
                store.send(.signOut)
            default:
                break
            }
        }

        private static let signupRequired = [
            RequiredConsent(item: .age14, version: "1"),
            RequiredConsent(item: .terms, version: "v1.4"),
            RequiredConsent(item: .privacy, version: "v1.8"),
        ]
    }

    private final class DemoFeed<Value: Sendable>: Sendable {
        let values: AsyncStream<Value>
        private let continuation: AsyncStream<Value>.Continuation

        init(_ initial: Value) {
            (values, continuation) = AsyncStream.makeStream(of: Value.self)
            continuation.yield(initial)
        }

        func send(_ value: Value) {
            continuation.yield(value)
        }
    }

    private final class DemoSignups: SignupConsenting {
        private let feed = DemoFeed<PendingSignup?>(nil)
        private let current = Mutex<PendingSignup?>(nil)
        private let result = Mutex<DomainResult<Void>?>(nil)

        /// 가입 완료의 결과입니다. 없으면 끝나지 않습니다.
        var completion: DomainResult<Void>? {
            get { result.withLock { $0 } }
            set { result.withLock { $0 = newValue } }
        }

        var pendingSignup: PendingSignup? {
            current.withLock { $0 }
        }

        func publish(_ signup: PendingSignup?) {
            current.withLock { $0 = signup }
            feed.send(signup)
        }

        func pendingSignups() -> AsyncStream<PendingSignup?> {
            feed.values
        }

        func completeSignup(
            consenting consents: [RequiredConsent]
        ) async throws(CancellationError) -> DomainResult<Void> {
            guard let completion else {
                try? await Task.sleep(for: .seconds(3600))
                throw CancellationError()
            }
            try? await Task.sleep(for: .milliseconds(500))
            return completion
        }

        func cancelSignup() {
            publish(nil)
        }
    }

    private final class DemoRecords: ConsentRecords {
        private let stored = Mutex<DomainResult<ConsentStatus>>(.success(ConsentStatus(required: [])))

        var result: DomainResult<ConsentStatus> {
            get { stored.withLock { $0 } }
            set { stored.withLock { $0 = newValue } }
        }

        func fetch() async throws(CancellationError) -> DomainResult<ConsentStatus> {
            try? await Task.sleep(for: .milliseconds(500))
            return result
        }

        func record(_ consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<ConsentStatus> {
            try? await Task.sleep(for: .milliseconds(500))
            return .success(ConsentStatus(required: []))
        }
    }

    private struct DemoAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    #Preview("가입 동의") {
        ConsentSheetContent(
            state: ConsentState(
                target: .signup(isExistingMember: false),
                phase: .required,
                required: [
                    RequiredConsent(item: .age14, version: "1"),
                    RequiredConsent(item: .terms, version: "v1.4"),
                    RequiredConsent(item: .privacy, version: "v1.8"),
                ],
                checked: [.terms]
            ),
            onIntent: { _ in }
        )
        .manyakTheme()
    }

    #Preview("재동의") {
        ConsentSheetContent(
            state: ConsentState(
                target: .member(.signedIn),
                phase: .required,
                required: [RequiredConsent(item: .privacy, version: "v1.9")]
            ),
            onIntent: { _ in }
        )
        .manyakTheme()
    }
#endif
