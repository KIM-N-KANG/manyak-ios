import ManyakAuth
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakLegal

/// `send` 뒤의 Intent 처리, 시작한 작업의 대역 호출과 Event 반영은 따로 메인 액터에 도착합니다.
/// 그래서 대역의 호출 수를 기다린 뒤 `state`를 확인할 때는 그 호출을 시작한 Intent의 Event가 반영된 것도 함께 기다립니다.
@MainActor
@Suite("필수 동의 Store")
struct ConsentStoreTests {
    private let records = FakeRecords()
    private let signups = FakeSignups()
    private let session = Feed<SessionState>(.pending)
    private let signOuts = Counter()

    fileprivate static let required = [
        RequiredConsent(item: .age14, version: "1"),
        RequiredConsent(item: .terms, version: "v1.4"),
        RequiredConsent(item: .privacy, version: "v1.8"),
    ]

    private func makeStore(holdsSheet: Bool = false) -> ConsentStore {
        let session = session
        let store = ConsentStore(
            records: records,
            signups: signups,
            sessionStates: { session.values },
            holdsSheet: holdsSheet,
            signOut: { [signOuts] in signOuts.increment() }
        )
        store.send(.started)
        return store
    }

    /// 로그인 화면에서 가입 대기가 공개된 Store입니다.
    private func signupStore() async -> ConsentStore {
        let store = makeStore()
        session.send(.guest(notice: nil))
        signups.publish(PendingSignup(required: Self.required))
        #expect(await waitUntil { store.state.isSheetPresented })
        return store
    }

    /// 로그인 화면에서 로그인한 회원의 첫 확인을 기다리는 Store입니다.
    private func signedInStore() async -> ConsentStore {
        let store = makeStore()
        session.send(.guest(notice: nil))
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        return store
    }

    @Test("가입 대기는 로그인 화면 위에 시트를 두고 전체 동의가 필수와 선택 항목을 함께 켠다")
    func signupShowsSheet() async {
        let store = await signupStore()

        #expect(store.state.required == Self.required)
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })
        #expect(store.state.checked == Set(ConsentItem.allCases))

        store.send(.toggle(.terms))
        #expect(await waitUntil { !store.state.isEveryRequiredChecked })
        #expect(!store.state.isAllChecked)
    }

    @Test("필수 항목이 모자라면 제출하지 않는다")
    func incompleteChecksDoNotSubmit() async {
        let store = await signupStore()
        store.send(.toggle(.age14))
        store.send(.toggle(.terms))
        #expect(await waitUntil { store.state.checked.count == 2 })

        store.send(.submit)
        store.send(.toggle(.privacy))
        #expect(await waitUntil { store.state.checked.count == 3 })

        #expect(signups.completions.requests.isEmpty)
        #expect(!store.state.isSubmitting)
    }

    @Test("가입을 마치면 시트를 닫고 회원 동의를 다시 확인한 뒤 선택 항목의 답을 남긴다")
    func signupCompletionChecksMember() async {
        let store = await signupStore()
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })

        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 && store.state.isLocked })
        #expect(signups.completions.requests == [Self.required])

        // 가입 완료는 회원 공개 뒤에 대기를 지웁니다.
        session.send(.member)
        signups.publish(nil)
        signups.completions.finish(.success(()))
        #expect(await waitUntil { records.fetches.waitingCount == 1 && store.state.target == .member(.signedIn) })
        #expect(!store.state.isSheetPresented)
        #expect(!store.state.isSatisfied)

        records.fetches.finish(.success(ConsentStatus(required: [])))
        // 가입 완료 응답은 회원 확인 결과보다 늦게 닿을 수 있어 답은 완료 뒤에 채워질 수 있습니다.
        #expect(await waitUntil { store.state.isSatisfied && store.state.marketingAnswer == true })

        store.send(.marketingAnswerConsumed)
        #expect(await waitUntil { store.state.marketingAnswer == nil })
    }

    @Test("대기 해제가 회원 공개보다 먼저 닿아도 선택 항목의 답을 잃지 않는다")
    func pendingClearedBeforeMemberKeepsAnswer() async {
        let store = await signupStore()
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })
        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 })

        signups.publish(nil)
        #expect(await waitUntil { !store.state.isSheetPresented })
        signups.completions.finish(.success(()))
        #expect(await waitUntil { store.state.marketingAnswer == true })
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: [])))

        #expect(await waitUntil { store.state.isSatisfied })
        #expect(store.state.marketingAnswer == true)
    }

    @Test("가입 완료 응답이 대기 해제와 회원 공개보다 먼저 닿아도 선택 항목의 답을 잃지 않는다")
    func completionBeforePendingClearKeepsAnswer() async {
        let store = await signupStore()
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })
        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 })

        signups.completions.finish(.success(()))
        #expect(await waitUntil { store.state.marketingAnswer == true })
        signups.publish(nil)
        #expect(await waitUntil { store.state.target == nil })
        #expect(store.state.marketingAnswer == true)
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: [])))

        #expect(await waitUntil { store.state.isSatisfied })
        #expect(store.state.marketingAnswer == true)
    }

    @Test("이전 회원의 늦은 기록 결과는 다음 회원의 시트에 닿지 않는다")
    func previousMemberRecordIsDropped() async {
        let store = await signedInStore()
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .terms, version: "v1.5")])))
        #expect(await waitUntil { store.state.isSheetPresented })
        store.send(.toggle(.terms))
        #expect(await waitUntil { store.state.isEveryRequiredChecked })
        store.send(.submit)
        #expect(await waitUntil { records.records.waitingCount == 1 })

        session.send(.pending)
        session.send(.guest(notice: nil))
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.8")])))
        #expect(await waitUntil { store.state.required.first?.item == .privacy })

        // 이전 회원의 기록이 아직 끝나지 않았어도 다음 회원의 제출을 받습니다.
        store.send(.toggle(.privacy))
        #expect(await waitUntil { store.state.isEveryRequiredChecked })
        store.send(.submit)
        #expect(await waitUntil { records.records.waitingCount == 2 })
        #expect(records.records.requests.last == [RequiredConsent(item: .privacy, version: "v1.8")])

        records.records.finish(.failure(.unauthorized))
        records.records.finish(.success(ConsentStatus(required: [])))
        #expect(await waitUntil { store.state.isSatisfied })
        #expect(store.state.notice == nil)
    }

    @Test("대기가 남은 가입 실패는 같은 시트에서 다시 제출하게 하고 대기가 사라진 실패는 시트를 닫는다")
    func signupFailure() async {
        let store = await signupStore()
        store.send(.toggleAll)
        #expect(await waitUntil { store.state.isAllChecked })

        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 })
        signups.completions.finish(.failure(.network))
        #expect(await waitUntil { store.state.notice == .retryable })
        #expect(!store.state.isSubmitting)
        #expect(store.state.isAllChecked)

        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 })
        signups.publish(nil)
        signups.completions.finish(.failure(.unauthorized))
        #expect(await waitUntil { !store.state.isSheetPresented })
        #expect(store.state.notice == nil)
    }

    @Test("가입 대기의 로그아웃은 가입을 취소하고 세션을 끝내지 않는다")
    func signupSignOutCancels() async {
        let store = await signupStore()
        let declines = Counter()
        let collecting = Task { for await _ in store.effects() { declines.increment() } }
        defer { collecting.cancel() }

        store.send(.signOut)

        #expect(await waitUntil { !store.state.isSheetPresented })
        #expect(signups.cancelCount == 1)
        #expect(signOuts.value == 0)
        #expect(await waitUntil { declines.value == 1 })
    }

    @Test("저장 세션의 확인 실패는 시트 없이 시작 화면에 재시도만 두고 재시도가 다시 확인한다")
    func restoredFailureStaysOnStartScreen() async {
        let store = makeStore()
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })

        records.fetches.finish(.failure(.network))
        #expect(await waitUntil { store.state.showsStartFailure })
        #expect(!store.state.isSheetPresented)

        store.send(.retry)
        #expect(await waitUntil { records.fetches.waitingCount == 1 && store.state.isLocked })
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.9")])))

        #expect(await waitUntil { store.state.isSheetPresented })
        #expect(!store.state.showsStartFailure)
    }

    @Test("로그인 뒤 확인 실패는 시트 안에 재시도와 로그아웃을 두고 로그아웃은 세션을 끝낸다")
    func signedInFailureShowsSheet() async {
        let store = await signedInStore()

        records.fetches.finish(.failure(.server(status: 503, code: nil, requestId: nil)))
        #expect(await waitUntil { store.state.isSheetPresented })
        #expect(!store.state.showsStartFailure)

        store.send(.signOut)
        #expect(await waitUntil { signOuts.value == 1 && store.state.isLocked })

        session.send(.pending)
        #expect(await waitUntil { !store.state.isSheetPresented })
        #expect(!store.state.isLocked)
    }

    @Test("403은 이용 제한 안내와 로그아웃만 둔다")
    func forbiddenShowsLimit() async {
        let store = await signedInStore()

        records.fetches.finish(.failure(.accountSuspended))

        #expect(await waitUntil { store.state.phase == .forbidden })
        #expect(store.state.isSheetPresented)
        #expect(!store.state.isSatisfied)
    }

    @Test("기록 중 요구 버전이 바뀌었으면 시트를 닫지 않고 최신 요구를 다시 받아 체크를 비운다")
    func versionMismatchReloads() async {
        let store = await signedInStore()
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .terms, version: "v1.5")])))
        #expect(await waitUntil { store.state.isSheetPresented })
        store.send(.toggle(.terms))
        #expect(await waitUntil { store.state.isEveryRequiredChecked })

        store.send(.submit)
        #expect(await waitUntil { records.records.waitingCount == 1 })
        records.records.finish(.failure(.server(status: 400, code: "CONSENT_VERSION_MISMATCH", requestId: nil)))
        #expect(await waitUntil { records.fetches.waitingCount == 1 && store.state.isLocked })
        #expect(store.state.isSheetPresented)
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .terms, version: "v1.6")])))

        #expect(await waitUntil { store.state.required == [RequiredConsent(item: .terms, version: "v1.6")] })
        #expect(store.state.checked.isEmpty)
        #expect(store.state.notice == .versionMismatch)
        #expect(!store.state.isLocked)
        #expect(records.records.requests.count == 1)
    }

    @Test("회원이 끝나면 체크와 결과를 비우고 다음 회원을 새로 확인한다")
    func sessionChangeResets() async {
        let store = await signedInStore()
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .terms, version: "v1.5")])))
        #expect(await waitUntil { store.state.isSheetPresented })
        store.send(.toggle(.terms))
        store.send(.openDocument(.terms))
        #expect(await waitUntil { store.state.viewingDocument == .terms })

        session.send(.pending)
        #expect(await waitUntil { store.state.target == nil })
        #expect(store.state.checked.isEmpty)
        #expect(store.state.viewingDocument == nil)

        session.send(.guest(notice: nil))
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 && store.state.target == .member(.signedIn) })
    }

    @Test("문서를 열고 닫아도 체크가 그대로다")
    func documentKeepsChecks() async {
        let store = await signupStore()
        store.send(.toggle(.terms))
        store.send(.openDocument(.privacy))
        #expect(await waitUntil { store.state.viewingDocument == .privacy })

        store.send(.closeDocument)

        #expect(await waitUntil { store.state.viewingDocument == nil })
        #expect(store.state.checked == [.terms])
        #expect(store.state.isSheetPresented)
    }

    // 아래 세 테스트는 둘째 Intent를 첫 Intent의 Event가 반영되기 전에 보냅니다. 같은 메인 액터 차례에 연달아 보내면
    // Intent 처리가 Event 반영보다 먼저 돌 수 있어 한 테스트 안에서 여러 번 반복합니다. 경쟁은 확률적이라
    // 수정 전 코드에서도 200회 중 1~2회만 실패했습니다. 기다림 자체는 `MviStoreContractTests`가 결정적으로 검증합니다.
    private static let raceRounds = 50

    /// 반복마다 새 대역으로 만든 가입 대기 Store입니다. 대역의 흐름은 소비자 하나만 받습니다.
    private struct RaceRound {
        let signups = FakeSignups()
        let session = Feed<SessionState>(.guest(notice: nil))
        let store: ConsentStore

        @MainActor
        init() async {
            let session = session
            let store = ConsentStore(
                records: FakeRecords(),
                signups: signups,
                sessionStates: { session.values },
                signOut: {}
            )
            self.store = store
            store.send(.started)
            signups.publish(PendingSignup(required: ConsentStoreTests.required))
            let presented = await waitUntil { store.state.isSheetPresented }
            #expect(presented)
            store.send(.toggleAll)
            let allChecked = await waitUntil { store.state.isAllChecked }
            #expect(allChecked)
        }
    }

    @Test("광고성 알림을 끄고 곧바로 제출해도 끈 값을 답으로 남긴다")
    func marketingOffThenSubmitKeepsOff() async {
        for round in 0..<Self.raceRounds {
            let race = await RaceRound()
            let store = race.store

            store.send(.toggleMarketing)
            store.send(.submit)
            #expect(await waitUntil { race.signups.completions.waitingCount == 1 && store.state.isLocked })
            race.signups.completions.finish(.success(()))
            #expect(await waitUntil { store.state.marketingAnswer != nil })
            #expect(store.state.marketingAnswer == false, "\(round)회째에 끈 광고성 알림을 동의로 남겼습니다")
            #expect(!store.state.marketingOptIn)
        }
    }

    @Test("필수 항목을 끄고 곧바로 제출하면 제출하지 않는다")
    func requiredOffThenSubmitDoesNotSubmit() async {
        for round in 0..<Self.raceRounds {
            let race = await RaceRound()
            let store = race.store

            store.send(.toggle(.terms))
            store.send(.submit)
            store.send(.openDocument(.terms))
            #expect(await waitUntil { store.state.viewingDocument == .terms })
            #expect(race.signups.completions.requests.isEmpty, "\(round)회째에 끈 필수 항목을 제출했습니다")
            #expect(!store.state.isSubmitting)
        }
    }

    @Test("제출하고 곧바로 로그아웃해도 진행 중인 가입을 취소하지 않는다")
    func submitThenSignOutKeepsSignup() async {
        for round in 0..<Self.raceRounds {
            let race = await RaceRound()
            let store = race.store

            store.send(.submit)
            store.send(.signOut)
            #expect(await waitUntil { race.signups.completions.waitingCount == 1 && store.state.isLocked })
            #expect(race.signups.cancelCount == 0, "\(round)회째에 진행 중인 가입을 취소했습니다")
            race.signups.completions.finish(.success(()))
            #expect(await waitUntil { !store.state.isSubmitting })
        }
    }

    @Test("필수 항목이 없으면 전체 동의가 선택 항목을 켜고 끈다")
    func toggleAllWithoutRequiredTogglesMarketing() {
        var state = ConsentState(target: .signup(isExistingMember: false), phase: .required, required: [])

        state = ConsentStore.reduce(state, .allToggled)
        #expect(state.marketingOptIn)
        #expect(state.isAllChecked)
        state = ConsentStore.reduce(state, .allToggled)
        #expect(!state.marketingOptIn)
    }

    @Test("대상이 사라진 뒤 도착한 토글은 체크를 남기지 않는다")
    func togglesWithoutTargetAreIgnored() {
        let cleared = ConsentStore.reduce(
            ConsentState(target: .signup(isExistingMember: false), phase: .required, required: Self.required),
            .targetCleared
        )
        for event in [ConsentEvent.toggled(.terms), .allToggled, .marketingToggled] {
            #expect(ConsentStore.reduce(cleared, event) == cleared)
        }
    }

    @Test("연달아 온 토글은 앞 결과 위에 쌓인다")
    func consecutiveTogglesAccumulate() {
        var state = ConsentState(target: .signup(isExistingMember: false), phase: .required, required: Self.required)

        state = ConsentStore.reduce(state, .toggled(.age14))
        state = ConsentStore.reduce(state, .toggled(.terms))
        #expect(state.checked == [.age14, .terms])

        state = ConsentStore.reduce(state, .allToggled)
        #expect(state.isAllChecked)
        state = ConsentStore.reduce(state, .allToggled)
        #expect(state.checked.isEmpty)
        #expect(!state.marketingOptIn)

        state = ConsentStore.reduce(state, .marketingToggled)
        state = ConsentStore.reduce(state, .marketingToggled)
        #expect(!state.marketingOptIn)
    }

    @Test("제출, 재확인과 로그아웃 중에는 체크를 바꾸지 않는다")
    func lockedStateIgnoresToggles() {
        var base = ConsentState(target: .signup(isExistingMember: false), phase: .required, required: Self.required)
        base.checked = [.age14]
        let locks: [WritableKeyPath<ConsentState, Bool>] = [\.isSubmitting, \.isRefreshing, \.isSigningOut]
        let events: [ConsentEvent] = [.toggled(.terms), .allToggled, .marketingToggled]

        for lock in locks {
            var locked = base
            locked[keyPath: lock] = true
            for event in events {
                #expect(ConsentStore.reduce(locked, event) == locked)
            }
        }
    }
}

// 시트 위 X와 로그아웃 확인입니다.
extension ConsentStoreTests {
    @Test("시트 위 X는 로그아웃 확인만 띄우고 취소하면 시트와 체크가 그대로다")
    func closeAsksBeforeSignOut() async {
        let store = await signupStore()
        store.send(.toggle(.terms))

        store.send(.requestSignOut)
        #expect(await waitUntil { store.state.isSignOutConfirmationPresented })
        #expect(signups.cancelCount == 0)

        store.send(.dismissSignOutConfirmation)
        #expect(await waitUntil { !store.state.isSignOutConfirmationPresented })
        #expect(store.state.isSheetPresented)
        #expect(store.state.checked == [.terms])
        #expect(signups.cancelCount == 0)
    }

    @Test("로그아웃 확인에서 로그아웃하면 확인을 닫고 가입을 취소한다")
    func confirmedSignOutCancelsSignup() async {
        let store = await signupStore()

        store.send(.requestSignOut)
        #expect(await waitUntil { store.state.isSignOutConfirmationPresented })
        store.send(.signOut)

        #expect(await waitUntil { !store.state.isSheetPresented })
        #expect(!store.state.isSignOutConfirmationPresented)
        #expect(signups.cancelCount == 1)
    }

    @Test("신규 가입의 X는 가입을 그만둘지 묻고 기존 회원의 X는 로그아웃할지 묻는다")
    func closeTexts() async {
        let store = await signupStore()
        #expect(store.state.closeAccessibilityName == "가입 그만두기")
        #expect(store.state.closeConfirmTitle == "가입을 그만둘까요?")
        #expect(store.state.closeConfirmLabel == "그만두기")

        signups.publish(PendingSignup(required: Self.required, isExistingMember: true))
        #expect(await waitUntil { store.state.isReconsent })
        #expect(store.state.closeAccessibilityName == "로그아웃")
        #expect(store.state.closeConfirmTitle == "로그아웃할까요?")
        #expect(store.state.closeConfirmLabel == "로그아웃")

        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: Self.required)))
        #expect(await waitUntil { store.state.isSheetPresented })
        #expect(store.state.closeConfirmTitle == "로그아웃할까요?")
    }

    @Test("제출 중에는 X가 로그아웃 확인을 띄우지 않는다")
    func closeIgnoredWhileSubmitting() async {
        let store = await signupStore()
        store.send(.toggleAll)
        store.send(.openDocument(.terms))
        store.send(.submit)
        #expect(await waitUntil { signups.completions.waitingCount == 1 && store.state.isLocked })

        // Intent는 차례로 처리되므로 뒤에 보낸 문서 닫기가 반영되면 X도 처리된 뒤입니다.
        store.send(.requestSignOut)
        store.send(.closeDocument)
        #expect(await waitUntil { store.state.viewingDocument == nil })
        #expect(!store.state.isSignOutConfirmationPresented)
    }

    @Test("동의 결과를 받으면 열려 있던 로그아웃 확인을 닫는다")
    func loadedClosesSignOutConfirmation() {
        var state = ConsentState(target: .member(.signedIn), phase: .required, required: Self.required)
        state = ConsentStore.reduce(state, .signOutConfirmationChanged(true))

        #expect(!ConsentStore.reduce(state, .loaded(required: [])).isSignOutConfirmationPresented)
    }
}

// 콜드 스타트 스플래시가 걷힐 때까지 시트를 미루는 순서입니다.
extension ConsentStoreTests {
    @Test("미룬 시트는 확인 요청을 미루지 않고 결과가 와도 띄우지 않다가 루트가 풀면 띄운다")
    func heldSheetWaitsForRelease() async {
        let store = makeStore(holdsSheet: true)
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.9")])))

        #expect(await waitUntil { store.state.needsSheet })
        #expect(!store.state.isSheetPresented)

        store.send(.releaseSheet)
        #expect(await waitUntil { store.state.isSheetPresented })
    }

    @Test("확인 결과보다 먼저 풀리면 결과가 오는 대로 바로 띄운다")
    func releasedBeforeResultShowsAtOnce() async {
        let store = makeStore(holdsSheet: true)
        store.send(.releaseSheet)
        session.send(.member)
        #expect(await waitUntil { records.fetches.waitingCount == 1 })
        records.fetches.finish(.success(ConsentStatus(required: [RequiredConsent(item: .privacy, version: "v1.9")])))

        #expect(await waitUntil { store.state.isSheetPresented })
    }

    @Test("대상이 바뀌어 상태를 새로 만들어도 시트를 미루는지는 이어 가고 풀기만 바꾼다")
    func holdSurvivesTargetChanges() {
        let held = ConsentState(isSheetHeld: true)
        let events: [ConsentEvent] = [
            .checkStarted(.restored), .signupRequired(PendingSignup(required: Self.required)), .targetCleared,
        ]
        for event in events {
            #expect(ConsentStore.reduce(held, event).isSheetHeld)
        }
        #expect(!ConsentStore.reduce(held, .sheetReleased).isSheetHeld)
    }
}
