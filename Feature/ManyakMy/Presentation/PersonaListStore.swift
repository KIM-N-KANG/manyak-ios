import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import Observation

public enum PersonaListIntent: Sendable {
    /// 화면이 보였습니다. 들어올 때마다 서버 목록을 다시 읽습니다.
    case appeared
    case retry
    case add
    case openOptions(Persona)
    case dismissOptions
    case edit(Persona)
    /// 옵션 시트의 삭제하기입니다. 시트를 닫고 확인창을 띄웁니다.
    case requestDelete(Persona)
    case cancelDelete
    case confirmDelete
}

public enum PersonaListEvent: Sendable {
    case inputsChanged(personas: [Persona]?)
    case loadChanged(PersonaListLoad)
    case optionsChanged(Persona?)
    case deleteTargetChanged(Persona?)
    case deletingChanged(Bool)
}

public enum PersonaListEffect: Equatable, Sendable {
    case open(Route)
    case limitReached
    case deleted
    case deleteFailed
}

public enum PersonaListLoad: Equatable, Sendable {
    case loading
    case failed
    case ready
}

public struct PersonaListState: Equatable, Sendable {
    /// 저장소의 목록입니다. 받지 못했으면 `nil`입니다.
    var personas: [Persona]?
    var load = PersonaListLoad.loading
    var optionsTarget: Persona?
    var deleteTarget: Persona?
    var isDeleting = false

    /// 받아 둔 목록이 있으면 다시 읽는 중이나 실패에도 목록을 보입니다.
    var content: PersonaListContent {
        if let personas {
            return personas.isEmpty ? .empty : .list(personas)
        }
        return load == .failed ? .failed : .loading
    }
}

enum PersonaListContent: Equatable {
    case loading
    case failed
    case empty
    case list([Persona])
}

/// 페르소나 관리 목록의 Store입니다. 목록의 정본은 `PersonaRepository`이고 이 Store는 그 값을 비춥니다.
///
/// 펼침은 화면 상태이고 옵션 시트와 삭제 대상은 Store가 가집니다.
@MainActor
public final class PersonaListStore: MviStore<PersonaListIntent, PersonaListEvent, PersonaListState, PersonaListEffect>
{
    private enum Work: Hashable {
        case inputs
        case refresh
        case delete
    }

    private let personas: any PersonaEditing
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public convenience init(personas: PersonaRepository, analytics: any AnalyticsTracking) {
        self.init(source: personas, analytics: analytics)
    }

    init(source personas: any PersonaEditing, analytics: any AnalyticsTracking) {
        self.personas = personas
        self.analytics = analytics
        super.init(initialState: PersonaListState(personas: personas.personas))
    }

    public override func handle(_ intent: PersonaListIntent) async {
        switch intent {
        case .appeared:
            if !hasAppeared {
                hasAppeared = true
                analytics.track(.personaListViewed)
                observeInputs()
            }
            refresh()
        case .retry:
            refresh()
        case .add:
            // 상한에 막혀도 누른 것은 기록합니다. 상한은 저장소의 지금 목록으로 판단합니다.
            analytics.track(.personaListCreateButtonClicked)
            if (personas.personas?.count ?? 0) >= Persona.maxCount {
                emit(.limitReached)
            } else {
                emit(.open(.personaCreate(originStoryId: nil)))
            }
        case .openOptions(let persona):
            dispatch(.optionsChanged(persona))
        case .dismissOptions:
            dispatch(.optionsChanged(nil))
        case .edit(let persona):
            dispatch(.optionsChanged(nil))
            emit(.open(.personaEdit(personaId: persona.id)))
        case .requestDelete(let persona):
            dispatch(.optionsChanged(nil))
            dispatch(.deleteTargetChanged(persona))
        case .cancelDelete:
            // 삭제 중에는 확인창이 이미 닫혀 있어 이 Intent가 오지 않습니다. 삭제 작업이 대상을 비웁니다.
            if !isRunning(Work.delete) { dispatch(.deleteTargetChanged(nil)) }
        case .confirmDelete:
            // 삭제할 대상은 앞서 보낸 대상 지정이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            delete()
        }
    }

    public override nonisolated static func reduce(
        _ state: PersonaListState,
        _ event: PersonaListEvent
    ) -> PersonaListState {
        var state = state
        switch event {
        case .inputsChanged(let personas):
            state.personas = personas
        case .loadChanged(let load):
            state.load = load
        case .optionsChanged(let persona):
            state.optionsTarget = persona
        case .deleteTargetChanged(let persona):
            state.deleteTarget = persona
        case .deletingChanged(let isDeleting):
            state.isDeleting = isDeleting
        }
        return state
    }

    private func observeInputs() {
        let personas = personas
        let inputs = Observations { personas.personas }
        launch(Work.inputs) { output throws(CancellationError) in
            for await value in inputs {
                await output.send(.inputsChanged(personas: value))
            }
        }
    }

    private func refresh() {
        let personas = personas
        dispatch(.loadChanged(.loading))
        launch(Work.refresh, policy: .restart) { output throws(CancellationError) in
            switch try await personas.refreshPersonas() {
            case .success: await output.send(.loadChanged(.ready))
            case .failure: await output.send(.loadChanged(.failed))
            }
        }
    }

    private func delete() {
        guard let target = state.deleteTarget else { return }
        let personas = personas
        let analytics = analytics
        let started = launch(Work.delete) { output throws(CancellationError) in
            let result = try await personas.delete(id: target.id)
            await output.send(.deletingChanged(false))
            await output.send(.deleteTargetChanged(nil))
            switch result {
            case .success:
                analytics.track(.personaListPersonaDeleted)
                await output.emit(.deleted)
            case .failure:
                await output.emit(.deleteFailed)
            }
        }
        if started {
            dispatch(.deletingChanged(true))
        }
    }
}
