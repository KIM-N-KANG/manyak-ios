import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakMy

@MainActor
@Suite("페르소나 저장소")
struct PersonaRepositoryTests {
    private nonisolated static func item(_ id: String, name: String = "윤해솔") -> String {
        """
        {"id":"\(id)","name":"\(name)","description":"# 주인공\\n## 성별\\n여성\\n밝다",\
        "createdAt":"2026-11-01T00:00:00Z","updatedAt":"2026-11-01T00:00:00Z"}
        """
    }

    private func makeRepository(_ stub: HTTPStub) -> PersonaRepository {
        PersonaRepository(client: makeAuthorizedClient(stub), gate: SessionGate(clock: ManualClock()))
    }

    @Test("목록을 응답 순서대로 받는다")
    func refreshDecodesList() async throws {
        let stub = HTTPStub { _ in .json("[\(Self.item("a")),\(Self.item("b", name: "강하늘"))]") }
        let repository = makeRepository(stub)

        let list = try await repository.refreshPersonas().get()

        #expect(list.map(\.id) == ["a", "b"])
        #expect(repository.personas?.last?.name == "강하늘")
        #expect(stub.requests.first?.url?.path() == "/api/v1/users/me/personas")
    }

    @Test("상세에서 만든 항목은 다시 읽기가 실패해도 목록과 미리 선택에 남고 소비하면 지운다")
    func createKeepsCreatedPersona() async throws {
        let stub = HTTPStub { request in
            request.httpMethod == "POST"
                ? .json(Self.item("new"), status: 201) : .json(#"{"status":500}"#, status: 500)
        }
        let repository = makeRepository(stub)

        let created = try await repository.create(name: "윤해솔", description: "소개", originStoryId: "story-1").get()

        #expect(created.id == "new")
        #expect(repository.personas?.map(\.id) == ["new"])
        #expect(repository.createdPersona == CreatedPersona(storyId: "story-1", personaId: "new"))
        let body = try #require(stub.requests.first { $0.httpMethod == "POST" }?.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: body) as? [String: String] == ["name": "윤해솔", "description": "소개"]
        )

        repository.consumeCreatedPersona()
        #expect(repository.createdPersona == nil)
    }

    @Test("관리 목록에서 만든 항목은 미리 선택으로 남기지 않고 10개 상한 거절은 서버 오류로 돌려준다")
    func createFromListAndLimit() async throws {
        let stub = HTTPStub { request in
            switch request.httpMethod {
            case "POST": .json(#"{"status":409,"code":"CONFLICT"}"#, status: 409)
            default: .json("[]")
            }
        }
        let repository = makeRepository(stub)

        let result = try await repository.create(name: "이름", description: "소개", originStoryId: nil)

        guard case .failure(.server(status: 409, _, _)) = result else {
            Issue.record("409가 아닙니다: \(result)")
            return
        }
        #expect(repository.createdPersona == nil)
    }

    @Test("수정과 삭제는 응답을 목록에 먼저 반영하고 다시 읽으며 지운 항목의 미리 선택을 지운다")
    func updateAndDelete() async throws {
        let stub = HTTPStub { request in
            switch request.httpMethod {
            case "POST": .json(Self.item("a"), status: 201)
            case "PATCH": .json(Self.item("a", name: "새이름"))
            case "DELETE": HTTPStub.Response(status: 204)
            default: .json(#"{"status":503}"#, status: 503)
            }
        }
        let repository = makeRepository(stub)
        _ = try await repository.create(name: "윤해솔", description: "소개", originStoryId: "s").get()

        _ = try await repository.update(id: "a", name: "새이름", description: "소개").get()
        #expect(repository.personas?.first?.name == "새이름")
        #expect(stub.requests.contains { $0.httpMethod == "PATCH" && $0.url?.path().hasSuffix("/personas/a") == true })

        try await repository.delete(id: "a").get()
        #expect(repository.personas?.isEmpty == true)
        #expect(repository.createdPersona == nil)
    }

    @Test("로그아웃 정리는 목록과 미리 선택을 비우고 정리 전에 보낸 요청의 늦은 응답을 쓰지 않는다")
    func clearDropsLateResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json("[\(Self.item("a"))]")
        }
        let repository = makeRepository(stub)
        gates.open(1)
        _ = try await repository.refreshPersonas().get()

        let late = Task { try await repository.refreshPersonas() }
        #expect(await waitUntil { gates.arrivals == 2 })
        #expect(await repository.clearUserData())
        #expect(repository.personas == nil)
        gates.open(2)
        _ = try await late.value

        #expect(repository.personas == nil)
        #expect(repository.storeName == "my-personas")
    }

    @Test("변경 전에 시작한 목록 요청의 늦은 응답은 변경 결과를 덮지 않는다")
    func lateListBeforeChangeIsDropped() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { request in
            if request.httpMethod == "POST" {
                return .json(Self.item("new"), status: 201)
            }
            _ = try await gates.wait()
            return .json("[]")
        }
        let repository = makeRepository(stub)

        let late = Task { try await repository.refreshPersonas() }
        #expect(await waitUntil { gates.arrivals == 1 })
        let create = Task { try await repository.create(name: "윤해솔", description: "소개", originStoryId: nil) }
        #expect(await waitUntil { gates.arrivals == 2 })
        // 생성 응답은 목록에 먼저 들어가 있고, 그 전에 보낸 목록 요청의 빈 응답은 버립니다.
        gates.open(1)
        _ = try await late.value
        #expect(repository.personas?.map(\.id) == ["new"])
        gates.open(2)
        _ = try await create.value
    }
}
