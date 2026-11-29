import Foundation
import ManyakAnalytics
import ManyakCommon
import Observation

public enum ProfileEditIntent: Sendable {
    /// 화면이 처음 보였습니다. 받아 둔 프로필로 채우고 없으면 서버에서 읽습니다.
    case appeared
    /// 프로필 조회 실패 자리의 다시 시도입니다.
    case retry
    case nicknameChanged(String)
    case openPresetSheet
    case dismissPresetSheet
    case retryPresets
    case selectPreset(ProfilePreset)
    case submit
    /// 미저장 변경이나 저장 중일 때 화면이 그린 뒤로 버튼입니다.
    case back
    case dismissExitAlert
    case confirmExit
}

public enum ProfileEditEvent: Sendable {
    case loadChanged(ProfileEditLoad)
    case filled(MemberProfile)
    case nicknameChanged(String)
    case nicknameRejected(NicknameError)
    case presetSheetChanged(Bool)
    case presetLoadChanged(ProfileEditLoad)
    case presetsLoaded([ProfilePreset])
    case presetSelected(ProfilePreset)
    case submittingChanged(Bool)
    case exitAlertChanged(Bool)
}

public enum ProfileEditEffect: Equatable, Sendable {
    /// 저장 없이 들어온 화면으로 돌아갑니다.
    case close
    /// 저장했습니다. 화면이 알리고 들어온 화면으로 돌아갑니다.
    case saved
    case saveFailed
}

public enum ProfileEditLoad: Equatable, Sendable {
    case loading
    case failed
    case ready
}

/// 닉네임 칸 아래에 안내 대신 보이는 사유입니다. 앞의 둘은 저장 전 검사, 뒤의 둘은 서버 거절입니다.
public enum NicknameError: Equatable, Sendable {
    case tooShort
    case invalidCharacter
    case taken
    case rejected
}

public struct ProfileEditState: Equatable, Sendable {
    var load = ProfileEditLoad.loading
    /// 수정 전 값입니다. 바뀐 내용 판정과 이미지 표시의 기준입니다.
    var original: MemberProfile?
    var nickname = ""
    /// 시트에서 고른 프리셋입니다. 고르지 않았으면 원래 이미지를 그립니다.
    var selectedPreset: ProfilePreset?
    var nicknameError: NicknameError?
    var isSubmitting = false
    var isPresetSheetPresented = false
    var presetLoad = ProfileEditLoad.loading
    var presets: [ProfilePreset] = []
    var isExitAlertPresented = false

    var nicknameChanged: Bool {
        original.map { nickname != $0.nickname } ?? false
    }

    /// 주소를 모르는 프리셋이나 이미지가 없는 원래 프로필은 서로 같은 이미지로 보지 않습니다.
    var imageChanged: Bool {
        guard let selectedPreset else { return false }
        guard let url = selectedPreset.imageURL else { return true }
        return url != original?.profileImageURL
    }

    var isDirty: Bool {
        nicknameChanged || imageChanged
    }

    var canSave: Bool {
        load == .ready && isDirty && !isSubmitting
    }

    /// 시스템 뒤로 동작(가장자리 밀기와 뒤로 버튼)이 확인 없이 화면을 닫으면 안 되는 동안입니다.
    var blocksSystemBack: Bool {
        isDirty || isSubmitting
    }

    var imageURL: URL? {
        selectedPreset?.imageURL ?? original?.profileImageURL
    }

    /// 원래 이미지의 썸네일은 원래 이미지를 그릴 때만 씁니다. 고른 프리셋은 그 프리셋의 썸네일을 씁니다.
    var imageThumbnail: Data? {
        selectedPreset.map(\.thumbnail) ?? original?.profileThumbnail
    }
}

/// 프로필 수정 화면의 Store입니다. 수정 전 값은 받아 둔 프로필에서 한 번만 가져오고 없으면 서버에서 읽습니다.
/// 편집 중에 저장소 값이 바뀌어도 입력을 덮어쓰지 않습니다.
///
/// 저장이 성공하면 저장소가 응답을 쓰므로 마이가 바로 바뀐 값을 그립니다. 실패하면 입력을 둡니다.
@MainActor
public final class ProfileEditStore: MviStore<
    ProfileEditIntent, ProfileEditEvent, ProfileEditState, ProfileEditEffect
>
{
    private enum Work: Hashable {
        case load
        case presets
        case submit
    }

    private let profiles: any ProfileEditSource
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public convenience init(profiles: MemberProfileRepository, analytics: any AnalyticsTracking) {
        self.init(source: profiles, analytics: analytics)
    }

    init(source profiles: any ProfileEditSource, analytics: any AnalyticsTracking) {
        self.profiles = profiles
        self.analytics = analytics
        // 받아 둔 프로필이 있으면 처음부터 채워 들어오는 화면의 첫 프레임에 골격이 비치지 않게 합니다.
        let initial = profiles.profile.map { Self.reduce(ProfileEditState(), .filled($0)) } ?? ProfileEditState()
        super.init(initialState: initial)
    }

    public override func handle(_ intent: ProfileEditIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.profileEditViewed)
            load()
        case .retry:
            load()
        // 저장 중의 입력 잠금은 `reduce`가 합니다. 저장 시작이 반영되기 전 `state`로 판단하면 입력이 새어 듭니다.
        case .nicknameChanged(let nickname):
            dispatch(.nicknameChanged(nickname))
        // 아래 셋은 `state`로 보낼 값이나 이탈 확인을 정하므로 앞서 보낸 입력이 반영된 뒤에 판단합니다.
        // 반영 전 `state`를 보면 방금 고친 닉네임 대신 이전 값을 검사하거나 확인 없이 화면을 닫습니다.
        case .openPresetSheet:
            await awaitDispatchedEvents()
            openPresetSheet()
        case .dismissPresetSheet:
            dispatch(.presetSheetChanged(false))
        case .retryPresets:
            loadPresets()
        case .selectPreset(let preset):
            dispatch(.presetSelected(preset))
        case .submit:
            await awaitDispatchedEvents()
            submit()
        case .back:
            await awaitDispatchedEvents()
            back()
        case .dismissExitAlert:
            dispatch(.exitAlertChanged(false))
        case .confirmExit:
            dispatch(.exitAlertChanged(false))
            emit(.close)
        }
    }

    public override nonisolated static func reduce(
        _ state: ProfileEditState,
        _ event: ProfileEditEvent
    ) -> ProfileEditState {
        var state = state
        switch event {
        case .loadChanged(let load):
            state.load = load
        case .filled(let profile):
            // 다시 시도로 늦게 온 값이 이미 고친 입력을 덮지 않게 처음 한 번만 채웁니다.
            guard state.original == nil else { break }
            state.original = profile
            state.nickname = profile.nickname
            state.load = .ready
        case .nicknameChanged(let nickname):
            guard !state.isSubmitting else { break }
            state.nickname = NicknameRule.limited(nickname)
            state.nicknameError = nil
        case .nicknameRejected(let error):
            state.nicknameError = error
        case .presetSheetChanged(let isPresented):
            state.isPresetSheetPresented = isPresented
        case .presetLoadChanged(let load):
            state.presetLoad = load
        case .presetsLoaded(let presets):
            state.presets = presets
            state.presetLoad = .ready
        case .presetSelected(let preset):
            guard !state.isSubmitting else { break }
            state.selectedPreset = preset
            state.isPresetSheetPresented = false
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        case .exitAlertChanged(let isPresented):
            state.isExitAlertPresented = isPresented
        }
        return state
    }

    private func openPresetSheet() {
        guard state.load == .ready, !state.isSubmitting else { return }
        dispatch(.presetSheetChanged(true))
        // 한 번 받은 목록은 화면이 사는 동안 씁니다. 순서와 구성은 서버가 정합니다.
        if state.presetLoad != .ready {
            loadPresets()
        }
    }

    private func back() {
        if state.isExitAlertPresented {
            dispatch(.exitAlertChanged(false))
        } else if state.isSubmitting {
            // 요청이 끝나기 전에 나가면 Store와 함께 요청이 취소돼 결과를 알 수 없습니다.
            return
        } else if state.isDirty {
            dispatch(.exitAlertChanged(true))
        } else {
            emit(.close)
        }
    }

    private func load() {
        if let cached = profiles.profile {
            dispatch(.filled(cached))
            return
        }
        let profiles = profiles
        dispatch(.loadChanged(.loading))
        launch(Work.load) { output throws(CancellationError) in
            switch try await profiles.refresh() {
            case .success(let profile): await output.send(.filled(profile))
            case .failure: await output.send(.loadChanged(.failed))
            }
        }
    }

    private func loadPresets() {
        let profiles = profiles
        launch(Work.presets) { output throws(CancellationError) in
            await output.send(.presetLoadChanged(.loading))
            switch try await profiles.presets() {
            case .success(let presets): await output.send(.presetsLoaded(presets))
            case .failure: await output.send(.presetLoadChanged(.failed))
            }
        }
    }

    private func submit() {
        let state = state
        guard state.canSave else { return }
        let nicknameChanged = state.nicknameChanged
        let imageChanged = state.imageChanged
        if nicknameChanged, let violation = NicknameRule.violation(state.nickname) {
            dispatch(.nicknameRejected(violation))
            return
        }
        let nickname = nicknameChanged ? state.nickname : nil
        let presetKey = imageChanged ? state.selectedPreset?.key : nil
        let profiles = profiles
        let analytics = analytics
        let started = launch(Work.submit) { output throws(CancellationError) in
            switch try await profiles.saveProfile(nickname: nickname, presetKey: presetKey) {
            case .success:
                // 화면이 곧 사라지므로 잠금은 풀지 않습니다. 풀면 나가는 동안 버튼이 되살아납니다.
                analytics.track(.profileEditCompleted(nicknameChanged: nicknameChanged, imageChanged: imageChanged))
                await output.emit(.saved)
            case .failure(let error):
                await output.send(.submittingChanged(false))
                if let rejection = NicknameError(saveFailure: error) {
                    await output.send(.nicknameRejected(rejection))
                } else {
                    await output.emit(.saveFailed)
                }
            }
        }
        if started {
            dispatch(.submittingChanged(true))
        }
    }
}

extension NicknameError {
    /// 409는 닉네임 중복, 400은 서버의 입력 거절입니다. 그 밖의 실패는 필드 오류가 아니라 저장 실패 안내입니다.
    init?(saveFailure error: DomainError) {
        guard case .server(let status, _, _) = error else { return nil }
        switch status {
        case 409: self = .taken
        case 400: self = .rejected
        default: return nil
        }
    }
}

/// 닉네임 입력 규칙입니다. 완성형 한글, 영문과 숫자로 2자에서 20자까지입니다.
enum NicknameRule {
    static let minLength = 2
    static let maxLength = 20

    /// 입력창은 20자에서 멈춥니다.
    static func limited(_ nickname: String) -> String {
        String(nickname.prefix(maxLength))
    }

    /// 허용하지 않는 글자를 먼저 보고 그다음 길이를 봅니다. 공백과 단독 자모도 허용하지 않는 글자입니다.
    static func violation(_ nickname: String) -> NicknameError? {
        if !nickname.allSatisfy(isAllowed) {
            return .invalidCharacter
        }
        if nickname.count < minLength {
            return .tooShort
        }
        return nil
    }

    private static func isAllowed(_ character: Character) -> Bool {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
        switch scalar.value {
        case 0xAC00...0xD7A3, 0x41...0x5A, 0x61...0x7A, 0x30...0x39: return true
        default: return false
        }
    }
}

/// 프로필 수정 화면이 회원 정보를 읽고 쓰는 통로입니다. 앱은 `MemberProfileRepository`를 넘기고 확인 화면은 대역을 넘깁니다.
@MainActor
protocol ProfileEditSource: AnyObject, Sendable {
    var profile: MemberProfile? { get }
    func refresh() async throws(CancellationError) -> DomainResult<MemberProfile>
    func presets() async throws(CancellationError) -> DomainResult<[ProfilePreset]>
    func saveProfile(
        nickname: String?,
        presetKey: String?
    ) async throws(CancellationError) -> DomainResult<MemberProfile>
}

extension MemberProfileRepository: ProfileEditSource {}
