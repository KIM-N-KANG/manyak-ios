#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakNavigation
    import Observation
    import SwiftUI

    /// 페르소나 관리 확인용 화면입니다. 앱 셸과 라우터가 생기기 전까지 관리 목록에서 생성과 수정 화면을 쌓아 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 결과를 돌려줍니다. 실행 인자 `-personaScenario <이름>`으로 상태를 고릅니다.
    /// 이름은 `PersonaScenario`의 원시 값입니다.
    public struct PersonaPreview: View {
        @State private var path: [Route] = []
        @State private var personas: PreviewPersonas
        private let scenario: PersonaScenario

        public init() {
            let scenario =
                PersonaScenario(rawValue: UserDefaults.standard.string(forKey: "personaScenario") ?? "") ?? .list
            self.scenario = scenario
            _personas = State(wrappedValue: PreviewPersonas(scenario: scenario))
        }

        public var body: some View {
            NavigationStack(path: $path) {
                PersonaListScreen(
                    store: PersonaListStore(source: personas, analytics: PreviewPersonaAnalytics()),
                    onNavigate: { path.append($0) }
                )
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .personaCreate(let originStoryId):
                        form(.create(originStoryId: originStoryId))
                    case .personaEdit(let personaId):
                        form(.edit(personaId: personaId))
                    default:
                        EmptyView()
                    }
                }
            }
            .task {
                switch scenario {
                case .create, .saving, .validation: path = [.personaCreate(originStoryId: nil)]
                case .edit: path = [.personaEdit(personaId: "p1")]
                case .editNotFound: path = [.personaEdit(personaId: "missing")]
                default: break
                }
            }
        }

        private func form(_ mode: PersonaFormMode) -> some View {
            PersonaFormScreen(
                store: PersonaFormStore(mode: mode, source: personas, analytics: PreviewPersonaAnalytics()),
                onClose: { path.removeLast() }
            )
        }
    }

    enum PersonaScenario: String {
        /// 페르소나 세 개입니다. 삭제는 성공합니다.
        case list
        /// 만든 페르소나가 없습니다.
        case empty
        /// 목록을 받는 중입니다.
        case loading
        /// 목록을 받지 못했습니다.
        case failed
        /// 10개를 모두 만들었습니다. 추가가 상한 안내를 보입니다.
        case full
        /// 생성 화면입니다. 저장은 1초 뒤 성공합니다.
        case create
        /// 생성 화면에서 빈 칸으로 저장해 칸마다 오류를 둡니다.
        case validation
        /// 생성 화면의 저장이 끝나지 않습니다.
        case saving
        /// 첫 페르소나의 수정 화면입니다.
        case edit
        /// 목록에 없는 페르소나의 수정 화면입니다.
        case editNotFound
    }

    @MainActor
    @Observable
    private final class PreviewPersonas: PersonaEditing {
        var personas: [Persona]?
        @ObservationIgnored private let scenario: PersonaScenario

        init(scenario: PersonaScenario) {
            self.scenario = scenario
            switch scenario {
            case .loading, .failed: personas = nil
            case .empty: personas = []
            case .full: personas = (1...Persona.maxCount).map(Self.sample)
            default: personas = (1...3).map(Self.sample)
            }
        }

        private static func sample(_ index: Int) -> Persona {
            let features = [
                "## 성격\n겁이 많지만 한번 정한 일은 끝까지 해내는 편이다.\n\n## 말투\n평소엔 존댓말을 쓰지만 친해지면 장난을 자주 친다.",
                "밝고 사교적이다. 처음 보는 사람에게도 먼저 말을 건다.",
                "## 직업\n탐정",
            ]
            return Persona(
                id: "p\(index)",
                name: ["윤해솔", "강하늘", "서도윤"][(index - 1) % 3] + (index > 3 ? " \(index)" : ""),
                description: PersonaDescription.compose(
                    gender: index.isMultiple(of: 2) ? .male : .female,
                    feature: features[(index - 1) % 3]
                )
            )
        }

        func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]> {
            switch scenario {
            case .loading:
                try? await Task.sleep(for: .seconds(3600))
                return .failure(.network)
            case .failed:
                try? await Task.sleep(for: .milliseconds(400))
                return .failure(.network)
            default:
                try? await Task.sleep(for: .milliseconds(300))
                return .success(personas ?? [])
            }
        }

        func create(
            name: String,
            description: String,
            originStoryId: String?
        ) async throws(CancellationError) -> DomainResult<Persona> {
            if scenario == .saving {
                try? await Task.sleep(for: .seconds(3600))
                return .failure(.network)
            }
            try? await Task.sleep(for: .seconds(1))
            let persona = Persona(id: UUID().uuidString, name: name, description: description)
            personas = (personas ?? []) + [persona]
            return .success(persona)
        }

        func update(
            id: String,
            name: String,
            description: String
        ) async throws(CancellationError) -> DomainResult<Persona> {
            try? await Task.sleep(for: .seconds(1))
            let persona = Persona(id: id, name: name, description: description)
            personas = personas?.map { $0.id == id ? persona : $0 }
            return .success(persona)
        }

        func delete(id: String) async throws(CancellationError) -> DomainResult<Void> {
            try? await Task.sleep(for: .milliseconds(500))
            personas = personas?.filter { $0.id != id }
            return .success(())
        }
    }

    private struct PreviewPersonaAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
