import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

private let presetsBody = """
    [{"key":"이야기꾼","imageUrl":"https://cdn.manyak.app/profile/storyteller.png","thumbnailBase64":null},
     {"key":"모험가","imageUrl":"https://cdn.manyak.app/profile/adventurer.png","thumbnailBase64":"AAEC"}]
    """

@Suite("닉네임 규칙")
struct NicknameRuleTests {
    @Test("완성형 한글, 영문, 숫자만 받고 글자 검사를 길이보다 먼저 한다")
    func validatesCharactersThenLength() {
        #expect(NicknameRule.violation("이야기꾼") == nil)
        #expect(NicknameRule.violation("Manyak2") == nil)
        #expect(NicknameRule.violation("가") == .tooShort)
        #expect(NicknameRule.violation("ㄱ") == .invalidCharacter)
        #expect(NicknameRule.violation("이야기 꾼") == .invalidCharacter)
        #expect(NicknameRule.violation("이야기꾼!") == .invalidCharacter)
        #expect(NicknameRule.violation("마냑😀") == .invalidCharacter)
        #expect(NicknameRule.violation("") == .tooShort)
    }

    @Test("입력은 20자에서 멈춘다")
    func limitsToTwentyCharacters() {
        #expect(NicknameRule.limited(String(repeating: "가", count: 25)).count == 20)
        #expect(NicknameRule.limited("짧음") == "짧음")
    }
}

@MainActor
@Suite("프로필 수정 Store")
struct ProfileEditStoreTests {
    private struct Fixture {
        let store: ProfileEditStore
        let repository: MemberProfileRepository
        let stub: HTTPStub
        let analytics: AnalyticsLog
        let effects: EffectLog
    }

    /// Store가 내보낸 Effect를 도착 순서대로 모읍니다.
    @MainActor
    final class EffectLog {
        private(set) var received: [ProfileEditEffect] = []

        init(_ store: ProfileEditStore) {
            Task { [weak self] in
                for await effect in store.effects() {
                    self?.received.append(effect)
                }
            }
        }
    }

    private func makeStore(
        cached: Bool = true,
        patch: @escaping @Sendable (URLRequest) async throws -> HTTPStub.Response = { _ in
            .json(meBody(nickname: "새닉네임"))
        }
    ) async throws -> Fixture {
        let stub = HTTPStub { request in
            switch (request.httpMethod, request.url?.path() ?? "") {
            case ("PATCH", _): try await patch(request)
            case (_, let path) where path.hasSuffix("profile-presets"): .json(presetsBody)
            default: .json(meBody())
            }
        }
        let clock = ManualClock()
        let repository = MemberProfileRepository(
            client: makeAuthorizedClient(stub),
            gate: SessionGate(clock: clock),
            suites: makeSuites(),
            clock: clock
        )
        if cached {
            try await repository.refresh().get()
        }
        let analytics = AnalyticsLog()
        let store = ProfileEditStore(profiles: repository, analytics: analytics)
        return Fixture(
            store: store,
            repository: repository,
            stub: stub,
            analytics: analytics,
            effects: EffectLog(store)
        )
    }

    private func body(of request: URLRequest?) throws -> [String: String] {
        let data = try #require(request?.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
    }

    @Test("받아 둔 프로필로 한 번 채우고 요청하지 않는다")
    func fillsFromCache() async throws {
        let fixture = try await makeStore()
        // 받아 둔 프로필로 처음부터 채워져 있습니다.
        #expect(fixture.store.state.load == .ready)
        fixture.store.send(.appeared)

        #expect(await waitUntil { fixture.analytics.names == ["client_profileEdit_viewed"] })
        #expect(fixture.store.state.nickname == "이야기꾼")
        #expect(!fixture.store.state.isDirty)
        #expect(fixture.stub.requests.count == 1)
        #expect(fixture.analytics.names == ["client_profileEdit_viewed"])
    }

    @Test("받아 둔 프로필이 없으면 서버에서 읽는다")
    func loadsWhenNotCached() async throws {
        let fixture = try await makeStore(cached: false)
        fixture.store.send(.appeared)

        #expect(await waitUntil { fixture.store.state.load == .ready })
        #expect(fixture.store.state.original?.nickname == "이야기꾼")
    }

    @Test("바뀐 닉네임만 보내고 성공하면 저장소를 바꾸고 무엇이 바뀌었는지 기록한 뒤 저장 안내를 낸다")
    func savesChangedNicknameOnly() async throws {
        let fixture = try await makeStore()
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.load == .ready })

        fixture.store.send(.nicknameChanged("새닉네임"))
        #expect(await waitUntil { fixture.store.state.canSave })
        fixture.store.send(.submit)

        #expect(await waitUntil { fixture.effects.received == [.saved] })
        let patch = fixture.stub.requests.last
        #expect(patch?.httpMethod == "PATCH")
        #expect(patch?.url?.absoluteString == "https://dev-api.manyak.app/api/v1/users/me")
        #expect(try body(of: patch) == ["nickname": "새닉네임"])
        #expect(fixture.repository.profile?.nickname == "새닉네임")
        #expect(fixture.analytics.names.last == "client_profileEdit_completed")
        // 화면이 곧 사라지므로 잠금을 풀지 않습니다.
        #expect(fixture.store.state.isSubmitting)
    }

    @Test("고른 프리셋만 키로 보내고 원래 이미지와 같은 프리셋은 바뀐 것으로 보지 않는다")
    func savesPresetKey() async throws {
        let fixture = try await makeStore()
        fixture.store.send(.appeared)
        fixture.store.send(.openPresetSheet)
        #expect(await waitUntil { fixture.store.state.presetLoad == .ready })
        let presets = fixture.store.state.presets

        fixture.store.send(.selectPreset(presets[0]))
        #expect(await waitUntil { fixture.store.state.selectedPreset == presets[0] })
        #expect(!fixture.store.state.isDirty)
        #expect(!fixture.store.state.isPresetSheetPresented)

        fixture.store.send(.selectPreset(presets[1]))
        #expect(await waitUntil { fixture.store.state.isDirty })
        fixture.store.send(.submit)

        #expect(await waitUntil { fixture.effects.received == [.saved] })
        #expect(try body(of: fixture.stub.requests.last) == ["profileImagePreset": "모험가"])
    }

    @Test("주소를 모르는 프리셋은 원래 이미지가 없어도 바뀐 것으로 본다")
    func presetWithoutURLCountsAsChange() {
        var state = ProfileEditStore.reduce(
            ProfileEditState(),
            .filled(
                MemberProfile(
                    id: "1",
                    nickname: "이야기꾼",
                    profileImageURL: nil,
                    profileThumbnail: nil,
                    linkedProviders: [],
                    creditBalance: 0,
                    attendedToday: false
                )
            )
        )
        state = ProfileEditStore.reduce(
            state,
            .presetSelected(ProfilePreset(key: "모험가", imageURL: nil, thumbnail: nil))
        )
        #expect(state.imageChanged)
    }

    @Test("프리셋은 처음 시트를 열 때 한 번만 읽는다")
    func loadsPresetsOnce() async throws {
        let fixture = try await makeStore()
        fixture.store.send(.appeared)
        fixture.store.send(.openPresetSheet)
        #expect(await waitUntil { fixture.store.state.presetLoad == .ready })
        fixture.store.send(.dismissPresetSheet)
        fixture.store.send(.openPresetSheet)
        #expect(await waitUntil { fixture.store.state.isPresetSheetPresented })

        let presetRequests = fixture.stub.requests.filter { $0.url?.path().hasSuffix("profile-presets") == true }
        #expect(presetRequests.count == 1)
    }

    @Test("저장 전 검사에 걸리면 요청하지 않고 필드 오류를 두며 고치면 오류가 풀린다")
    func validatesBeforeSaving() async throws {
        let fixture = try await makeStore()
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.load == .ready })

        fixture.store.send(.nicknameChanged("이 야기"))
        // 화면은 입력이 반영된 뒤에야 저장을 누를 수 있으므로 반영을 기다린 뒤 보냅니다.
        #expect(await waitUntil { fixture.store.state.nickname == "이 야기" })
        fixture.store.send(.submit)
        #expect(await waitUntil { fixture.store.state.nicknameError == .invalidCharacter })
        fixture.store.send(.nicknameChanged("가"))
        #expect(await waitUntil { fixture.store.state.nicknameError == nil })
        fixture.store.send(.submit)
        #expect(await waitUntil { fixture.store.state.nicknameError == .tooShort })

        #expect(fixture.stub.requests.allSatisfy { $0.httpMethod != "PATCH" })
    }

    @Test("409는 중복, 400은 거절 필드 오류이고 그 밖의 실패는 저장 실패 안내이며 모두 입력을 둔다")
    func mapsSaveFailures() async throws {
        let statuses = Mutex([409, 400, 500])
        let fixture = try await makeStore { _ in
            let status = statuses.withLock { $0.removeFirst() }
            return .json(#"{"status":\#(status),"code":"NICKNAME_TAKEN"}"#, status: status)
        }
        fixture.store.send(.appeared)
        fixture.store.send(.nicknameChanged("새닉네임"))
        #expect(await waitUntil { fixture.store.state.canSave })

        fixture.store.send(.submit)
        #expect(await waitUntil { fixture.store.state.nicknameError == .taken && !fixture.store.state.isSubmitting })
        fixture.store.send(.submit)
        #expect(await waitUntil { fixture.store.state.nicknameError == .rejected && !fixture.store.state.isSubmitting })
        fixture.store.send(.submit)
        #expect(await waitUntil { fixture.effects.received == [.saveFailed] })

        #expect(fixture.store.state.nickname == "새닉네임")
        #expect(fixture.repository.profile?.nickname == "이야기꾼")
    }

    @Test("미저장 변경의 뒤로는 확인을 띄우고 나가기를 고르면 닫으며 변경이 없으면 바로 닫는다")
    func backAsksBeforeLeaving() async throws {
        let fixture = try await makeStore()
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.load == .ready })

        fixture.store.send(.back)
        #expect(await waitUntil { fixture.effects.received == [.close] })

        fixture.store.send(.nicknameChanged("새닉네임"))
        #expect(await waitUntil { fixture.store.state.isDirty })
        fixture.store.send(.back)
        #expect(await waitUntil { fixture.store.state.isExitAlertPresented })
        #expect(fixture.store.state.blocksSystemBack)
        fixture.store.send(.dismissExitAlert)
        #expect(await waitUntil { !fixture.store.state.isExitAlertPresented })
        #expect(fixture.store.state.nickname == "새닉네임")

        fixture.store.send(.back)
        #expect(await waitUntil { fixture.store.state.isExitAlertPresented })
        fixture.store.send(.confirmExit)
        #expect(await waitUntil { fixture.effects.received == [.close, .close] })
    }

    @Test("저장 중에는 뒤로와 입력을 받지 않는다")
    func savingBlocksLeaving() async throws {
        let gates = ResponseGates()
        let fixture = try await makeStore { _ in
            _ = try await gates.wait()
            return .json(meBody(nickname: "새닉네임"))
        }
        fixture.store.send(.appeared)
        fixture.store.send(.nicknameChanged("새닉네임"))
        #expect(await waitUntil { fixture.store.state.canSave })
        fixture.store.send(.submit)
        #expect(await waitUntil { gates.arrivals == 1 && fixture.store.state.isSubmitting })

        fixture.store.send(.back)
        fixture.store.send(.nicknameChanged("또다른"))
        fixture.store.send(.openPresetSheet)
        try await Task.sleep(for: .milliseconds(50))
        #expect(!fixture.store.state.isExitAlertPresented)
        #expect(!fixture.store.state.isPresetSheetPresented)
        #expect(fixture.store.state.nickname == "새닉네임")
        #expect(fixture.effects.received.isEmpty)

        gates.open(1)
        #expect(await waitUntil { fixture.effects.received == [.saved] })
    }

    @Test("저장 중에는 닉네임과 프리셋을 바꾸지 않는다")
    func submittingLocksInput() {
        var state = ProfileEditState()
        state.nickname = "이야기꾼"
        state.isSubmitting = true
        let preset = ProfilePreset(key: "프리셋", imageURL: nil, thumbnail: nil)

        #expect(ProfileEditStore.reduce(state, .nicknameChanged("다른닉네임")) == state)
        #expect(ProfileEditStore.reduce(state, .presetSelected(preset)) == state)
    }
}
