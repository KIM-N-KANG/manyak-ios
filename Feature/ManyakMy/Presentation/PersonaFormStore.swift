import ManyakAnalytics
import ManyakCommon
import Observation

/// 페르소나 폼이 만드는지 고치는지입니다.
public enum PersonaFormMode: Equatable, Sendable {
    /// `originStoryId`는 스토리 상세에서 왔을 때 그 스토리입니다. 저장하면 그 상세의 미리 선택으로 남깁니다.
    case create(originStoryId: String?)
    case edit(personaId: String)
}

public enum PersonaFormIntent: Sendable {
    case appeared
    case retry
    case nameChanged(String)
    case genderSelected(PersonaGender)
    case featureChanged(String)
    case submit
}

public enum PersonaFormEvent: Sendable {
    case loadChanged(PersonaFormLoad)
    case filled(Persona)
    case nameChanged(String)
    case genderSelected(PersonaGender)
    case featureChanged(String)
    case validated(PersonaFormErrors)
    case submittingChanged(Bool)
}

public enum PersonaFormEffect: Equatable, Sendable {
    /// 저장했습니다. 화면이 알리고 들어온 화면으로 돌아갑니다.
    case saved
    case saveFailed
    /// 만들기가 10개 상한으로 거절됐습니다.
    case limitReached
}

public enum PersonaFormLoad: Equatable, Sendable {
    case loading
    case failed
    case notFound
    case ready
}

/// 칸마다의 필수 입력 오류입니다. 고친 칸의 오류만 풉니다.
public struct PersonaFormErrors: Equatable, Sendable {
    var name = false
    var gender = false
    var feature = false

    var isEmpty: Bool {
        !name && !gender && !feature
    }
}

public struct PersonaFormState: Equatable, Sendable {
    let mode: PersonaFormMode
    var load: PersonaFormLoad
    var name = ""
    var gender: PersonaGender?
    var feature = ""
    var errors = PersonaFormErrors()
    var isSubmitting = false
    /// 고치는 중인 항목이 처음 채워졌는지입니다. 다시 시도의 늦은 응답이 입력을 덮지 않게 합니다.
    var isFilled = false

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }
}

/// 페르소나 생성과 수정 폼의 Store입니다. 두 화면이 같은 폼을 씁니다.
///
/// 소개 글의 조립과 분해는 `PersonaDescription`이 합니다. 저장이 성공하면 저장소가 목록을 먼저 고친 뒤 다시 읽습니다.
@MainActor
public final class PersonaFormStore: MviStore<
    PersonaFormIntent, PersonaFormEvent, PersonaFormState, PersonaFormEffect
>
{
    private enum Work: Hashable {
        case load
        case submit
    }

    /// 이름 칸의 상한입니다. 서버의 허용 길이는 덮어쓰지 않습니다.
    nonisolated static let nameMaxLength = 20
    /// 특징 칸의 상한입니다. 소개 글 전체가 서버 상한 안에 들어가도록 둡니다.
    nonisolated static let featureMaxLength = 500

    private let personas: any PersonaEditing
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public convenience init(mode: PersonaFormMode, personas: PersonaRepository, analytics: any AnalyticsTracking) {
        self.init(mode: mode, source: personas, analytics: analytics)
    }

    init(mode: PersonaFormMode, source personas: any PersonaEditing, analytics: any AnalyticsTracking) {
        self.personas = personas
        self.analytics = analytics
        super.init(initialState: PersonaFormState(mode: mode, load: mode.isEditing ? .loading : .ready))
    }

    public override func handle(_ intent: PersonaFormIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(state.isEditing ? .personaEditViewed : .personaCreateViewed)
            load()
        case .retry:
            load()
        // 저장 중의 입력 잠금은 `reduce`가 합니다. 저장 시작이 반영되기 전 `state`로 판단하면 입력이 새어 듭니다.
        case .nameChanged(let name):
            dispatch(.nameChanged(name))
        case .genderSelected(let gender):
            dispatch(.genderSelected(gender))
        case .featureChanged(let feature):
            dispatch(.featureChanged(feature))
        case .submit:
            // 보낼 이름과 특징은 앞서 보낸 입력이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            submit()
        }
    }

    public override nonisolated static func reduce(
        _ state: PersonaFormState,
        _ event: PersonaFormEvent
    ) -> PersonaFormState {
        var state = state
        switch event {
        case .loadChanged(let load):
            state.load = load
        case .filled(let persona):
            guard !state.isFilled else { break }
            // 서버에 있는 값은 자르지 않습니다. 상한보다 긴 이전 소개 글도 성별만 고쳐 저장할 때 내용을 잃지 않습니다.
            let profile = PersonaDescription.parse(persona.description)
            state.name = persona.name
            state.gender = profile.gender
            state.feature = profile.feature
            state.isFilled = true
            state.load = .ready
        case .nameChanged(let name):
            guard !state.isSubmitting else { break }
            state.name = limitedName(name)
            state.errors.name = false
        case .genderSelected(let gender):
            guard !state.isSubmitting else { break }
            state.gender = gender
            state.errors.gender = false
        case .featureChanged(let feature):
            guard !state.isSubmitting else { break }
            state.feature = limitedFeature(feature)
            state.errors.feature = false
        case .validated(let errors):
            state.errors = errors
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        }
        return state
    }

    /// 이름은 한 줄이라 탭과 줄바꿈을 공백으로 바꾸고 20자에서 멈춥니다.
    nonisolated static func limitedName(_ name: String) -> String {
        prefix(String(name.map { $0.isNewline || $0 == "\t" ? " " : $0 }), units: nameMaxLength)
    }

    nonisolated static func limitedFeature(_ feature: String) -> String {
        prefix(feature, units: featureMaxLength)
    }

    /// 서버는 글자 수를 UTF-16 단위로 셉니다. 그 단위의 상한 안에서 글자를 쪼개지 않고 자릅니다.
    nonisolated static func prefix(_ text: String, units limit: Int) -> String {
        var used = 0
        var result = ""
        for character in text {
            used += character.utf16.count
            guard used <= limit else { break }
            result.append(character)
        }
        return result
    }

    private func load() {
        guard case .edit(let personaId) = state.mode else { return }
        if let persona = personas.personas?.first(where: { $0.id == personaId }) {
            dispatch(.filled(persona))
            return
        }
        let personas = personas
        dispatch(.loadChanged(.loading))
        launch(Work.load) { output throws(CancellationError) in
            switch try await personas.refreshPersonas() {
            case .success(let list):
                if let persona = list.first(where: { $0.id == personaId }) {
                    await output.send(.filled(persona))
                } else {
                    await output.send(.loadChanged(.notFound))
                }
            case .failure:
                await output.send(.loadChanged(.failed))
            }
        }
    }

    private func submit() {
        let state = state
        guard state.load == .ready, !state.isSubmitting else { return }
        let name = state.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let feature = state.feature.trimmingCharacters(in: .whitespacesAndNewlines)
        let errors = PersonaFormErrors(name: name.isEmpty, gender: state.gender == nil, feature: feature.isEmpty)
        dispatch(.validated(errors))
        guard errors.isEmpty, let gender = state.gender else { return }
        let description = PersonaDescription.compose(gender: gender, feature: feature)
        let personas = personas
        let analytics = analytics
        let mode = state.mode
        let started = launch(Work.submit) { output throws(CancellationError) in
            let result: DomainResult<Persona>
            switch mode {
            case .create(let originStoryId):
                result = try await personas.create(name: name, description: description, originStoryId: originStoryId)
            case .edit(let personaId):
                result = try await personas.update(id: personaId, name: name, description: description)
            }
            switch result {
            case .success:
                // 화면이 곧 사라지므로 잠금은 풀지 않습니다.
                analytics.track(mode.isEditing ? .personaEditCompleted : .personaCreateCompleted)
                await output.emit(.saved)
            case .failure(let error):
                await output.send(.submittingChanged(false))
                if !mode.isEditing, case .server(409, _, _) = error {
                    await output.emit(.limitReached)
                } else {
                    await output.emit(.saveFailed)
                }
            }
        }
        guard started else { return }
        analytics.track(state.isEditing ? .personaEditFormSubmitted : .personaCreateFormSubmitted)
        dispatch(.submittingChanged(true))
    }
}

extension PersonaFormMode {
    var isEditing: Bool {
        if case .edit = self { return true }
        return false
    }
}

/// 페르소나 폼이 목록을 읽고 저장하는 통로입니다. 앱은 `PersonaRepository`를 넘기고 테스트는 대역을 넘깁니다.
@MainActor
protocol PersonaEditing: AnyObject, Sendable {
    var personas: [Persona]? { get }
    func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]>
    func create(
        name: String,
        description: String,
        originStoryId: String?
    ) async throws(CancellationError) -> DomainResult<Persona>
    func update(id: String, name: String, description: String) async throws(CancellationError) -> DomainResult<Persona>
    func delete(id: String) async throws(CancellationError) -> DomainResult<Void>
}

extension PersonaRepository: PersonaEditing {}
