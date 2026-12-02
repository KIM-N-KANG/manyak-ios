import ManyakCommon
import ManyakTesting
import Observation

@testable import ManyakMy

/// 페르소나 화면 Store 테스트의 저장소 대역입니다. 받은 요청을 기록하고 정해 둔 결과를 돌려줍니다.
/// 대역이 받은 생성과 수정 요청입니다.
struct SaveRequest: Equatable {
    let id: String?
    let name: String
    let description: String
    let originStoryId: String?
}

@MainActor
@Observable
final class FakePersonas: PersonaEditing {
    var personas: [Persona]?
    @ObservationIgnored var refreshResult: DomainResult<[Persona]>?
    @ObservationIgnored var saveResult: DomainResult<Persona> = .failure(.network)
    @ObservationIgnored var deleteResult: DomainResult<Void> = .success(())
    /// 있으면 삭제가 이 호출의 결과를 기다립니다. 삭제 중 상태를 보는 테스트가 씁니다.
    @ObservationIgnored var pendingDeletes: PendingCalls<Void>?
    @ObservationIgnored private(set) var refreshCount = 0
    @ObservationIgnored private(set) var created: [SaveRequest] = []
    @ObservationIgnored private(set) var updated: [SaveRequest] = []
    @ObservationIgnored private(set) var deleted: [String] = []

    init(personas: [Persona]? = nil) {
        self.personas = personas
    }

    func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]> {
        refreshCount += 1
        let result = refreshResult ?? .success(personas ?? [])
        if case .success(let list) = result {
            personas = list
        }
        return result
    }

    func create(
        name: String,
        description: String,
        originStoryId: String?
    ) async throws(CancellationError) -> DomainResult<Persona> {
        created.append(SaveRequest(id: nil, name: name, description: description, originStoryId: originStoryId))
        return saveResult
    }

    func update(id: String, name: String, description: String) async throws(CancellationError) -> DomainResult<Persona>
    {
        updated.append(SaveRequest(id: id, name: name, description: description, originStoryId: nil))
        return saveResult
    }

    func delete(id: String) async throws(CancellationError) -> DomainResult<Void> {
        deleted.append(id)
        let deleteResult = try await pendingDeletes?.call() ?? deleteResult
        if case .success = deleteResult {
            personas = personas?.filter { $0.id != id }
        }
        return deleteResult
    }
}

func persona(_ index: Int, description: String = "# 주인공\n## 성별\n여성\n밝다") -> Persona {
    Persona(id: "p\(index)", name: "이름\(index)", description: description)
}

/// Store가 내보낸 Effect를 도착 순서대로 모읍니다.
@MainActor
final class CollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}
