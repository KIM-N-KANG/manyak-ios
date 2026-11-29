import Foundation
import ManyakAuth
import ManyakCommon
import ManyakNetwork
import Observation

/// 페르소나의 기준 저장소입니다. 앱에 하나만 두고 마이와 스토리 상세가 같은 목록을 봅니다.
///
/// 메모리에만 둡니다. 상세와 마이가 들어올 때마다 서버 목록을 다시 읽으므로 디스크에 남길 이유가 없습니다.
/// 변경이 성공하면 응답으로 목록을 먼저 고치고 서버 목록을 다시 읽습니다. 다시 읽기가 실패해도 방금 만든
/// 페르소나가 목록에 있어야 상세가 미리 선택할 수 있습니다. 응답은 요청을 시작한 세션 세대가 아직 현재일 때만 씁니다.
@MainActor
@Observable
public final class PersonaRepository: PersonaAccess, UserScopedStore {
    public private(set) var personas: [Persona]?
    public private(set) var createdPersona: CreatedPersona?

    @ObservationIgnored private let client: AuthorizedHTTPClient
    @ObservationIgnored private let gate: SessionGate
    /// 목록 요청마다 오르는 번호입니다. 앞 요청의 늦은 응답이 나중 응답이나 정리 뒤 값을 덮지 않게 합니다.
    @ObservationIgnored private var issued: UInt64 = 0
    @ObservationIgnored private var floor: UInt64 = 0
    /// 정리한 횟수입니다. 응답을 기다리는 사이에 정리가 끼어들었으면 쓰지 않습니다.
    @ObservationIgnored private var clears: UInt64 = 0

    public init(client: AuthorizedHTTPClient, gate: SessionGate) {
        self.client = client
        self.gate = gate
    }

    public nonisolated var storeName: String {
        "my-personas"
    }

    @discardableResult
    public func refreshPersonas() async throws(CancellationError) -> DomainResult<[Persona]> {
        issued &+= 1
        let request = issued
        let clearsAtStart = clears
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        let result = try await client.send(HTTPRequest(.get, "users/me/personas"), decoding: [PersonaDTO].self)
            .map { $0.map(\.entity) }
        guard case .success(let list) = result else { return result }
        guard await gate.commit(work, { true }) != nil, clears == clearsAtStart else { return .failure(.unauthorized) }
        guard request > floor else { return personas.map { .success($0) } ?? result }
        floor = request
        personas = list
        return result
    }

    public func consumeCreatedPersona() {
        createdPersona = nil
    }

    /// - Parameter originStoryId: 스토리 상세에서 왔으면 그 스토리입니다. 성공하면 그 상세의 미리 선택으로 남깁니다.
    public func create(
        name: String,
        description: String,
        originStoryId: String?
    ) async throws(CancellationError) -> DomainResult<Persona> {
        try await change(
            HTTPRequest(.post, "users/me/personas", body: PersonaBody(name: name, description: description))
        ) {
            repository,
            persona in
            // 응답 전에 끝난 다른 목록 요청이 이미 새 항목을 넣었을 수 있습니다.
            repository.personas = (repository.personas ?? []).filter { $0.id != persona.id } + [persona]
            if let originStoryId {
                repository.createdPersona = CreatedPersona(storyId: originStoryId, personaId: persona.id)
            }
        }
    }

    public func update(
        id: String,
        name: String,
        description: String
    ) async throws(CancellationError) -> DomainResult<Persona> {
        let request = HTTPRequest(
            .patch,
            "users/me/personas/\(id)",
            body: PersonaBody(name: name, description: description)
        )
        return try await change(request) { repository, persona in
            repository.personas = repository.personas?.map { $0.id == id ? persona : $0 }
        }
    }

    public func delete(id: String) async throws(CancellationError) -> DomainResult<Void> {
        let clearsAtStart = clears
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        let result = try await client.send(HTTPRequest(.delete, "users/me/personas/\(id)"))
        guard case .success = result else { return result }
        guard await gate.commit(work, { true }) != nil, clears == clearsAtStart else { return .failure(.unauthorized) }
        invalidatePendingRefreshes()
        personas = personas?.filter { $0.id != id }
        if createdPersona?.personaId == id {
            createdPersona = nil
        }
        _ = try await refreshPersonas()
        return result
    }

    public func clearUserData() async -> Bool {
        clears &+= 1
        floor = issued
        personas = nil
        createdPersona = nil
        return true
    }

    /// 생성과 수정의 공통 처리입니다. 성공 응답을 목록에 먼저 반영한 뒤 서버 목록을 다시 읽습니다.
    private func change(
        _ request: HTTPRequest,
        apply: (PersonaRepository, Persona) -> Void
    ) async throws(CancellationError) -> DomainResult<Persona> {
        let clearsAtStart = clears
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        let result = try await client.send(request, decoding: PersonaDTO.self).map(\.entity)
        guard case .success(let persona) = result else { return result }
        guard await gate.commit(work, { true }) != nil, clears == clearsAtStart else { return .failure(.unauthorized) }
        invalidatePendingRefreshes()
        apply(self, persona)
        _ = try await refreshPersonas()
        return result
    }

    /// 변경 전에 시작한 목록 요청은 변경 전 목록이라 응답이 와도 쓰지 않습니다.
    private func invalidatePendingRefreshes() {
        floor = issued
    }
}

/// `users/me/personas` 응답의 항목입니다.
struct PersonaDTO: Decodable, Sendable {
    let id: String
    let name: String
    let description: String

    var entity: Persona {
        Persona(id: id, name: name, description: description)
    }
}

/// 생성과 수정의 본문입니다.
struct PersonaBody: Encodable, Sendable {
    let name: String
    let description: String
}
