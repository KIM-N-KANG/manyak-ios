import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakChat

@Suite("채팅 생성 스트림 요청")
struct ChatStreamAPITests {
    private let clock = ManualClock()
    private let listChanges = ChatListChanges()

    private static func sse(_ text: String, status: Int = 200) -> HTTPStub.Response {
        HTTPStub.Response(
            status: status,
            headers: ["Content-Type": "text/event-stream;charset=UTF-8"],
            body: Data(text.utf8)
        )
    }

    private func collect(
        _ stub: HTTPStub,
        _ request: ChatStreamRequest = .continue(
            userInput: "문을 연다",
            source: .typed,
            lastTurnId: nil,
            realtimeImage: false
        )
    ) async throws -> (ChatStreamEnd, [ChatStreamEvent]) {
        let received = Mutex<[ChatStreamEvent]>([])
        let api = ChatStreamAPI(client: makeAuthorizedClient(stub), clock: clock, listChanges: listChanges)
        let end = try await api.stream(chatId: "chat-1", request) { event in
            received.withLock { $0.append(event) }
        }
        return (end, received.withLock { $0 })
    }

    @Test("이어쓰기는 첫 턴도 lastTurnId를 null로 명시하고 realtimeImage를 늘 보낸다")
    func continueBody() async throws {
        let stub = HTTPStub { _ in Self.sse("event: completed\ndata: {}\n\n") }
        _ = try await collect(stub)
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/api/v1/chats/chat-1/turns/stream")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
        let body = try #require(request.httpBody.flatMap { String(data: $0, encoding: .utf8) })
        #expect(body.contains(#""lastTurnId":null"#))
        #expect(body.contains(#""realtimeImage":false"#))
        #expect(body.contains(#""userSource":"typed""#))
        #expect(!body.contains("sourceTurnId"))
    }

    @Test("추천에서 온 입력은 원본 턴과 1부터 센 순번을 싣고 원본 턴이 없으면 순번도 싣지 않는다")
    func choiceSource() async throws {
        let stub = HTTPStub { _ in Self.sse("event: completed\ndata: {}\n\n") }
        _ = try await collect(
            stub,
            .continue(userInput: "문", source: .choice(sourceTurnId: 7, order: 2), lastTurnId: 7, realtimeImage: true)
        )
        _ = try await collect(
            stub,
            .continue(
                userInput: "문",
                source: .editedChoice(sourceTurnId: nil, order: 1),
                lastTurnId: nil,
                realtimeImage: true
            )
        )
        let bodies = stub.requests.compactMap { $0.httpBody.flatMap { String(data: $0, encoding: .utf8) } }
        #expect(bodies[0].contains(#""userSource":"choice""#) && bodies[0].contains(#""sourceTurnId":7"#))
        #expect(bodies[0].contains(#""choiceOrder":2"#))
        #expect(bodies[1].contains(#""userSource":"edited_choice""#) && !bodies[1].contains("choiceOrder"))
    }

    @Test("재생성, 입력 수정은 각자의 경로로 POST하고 재연결은 본문 없는 GET이다")
    func otherRequests() async throws {
        let stub = HTTPStub { _ in Self.sse("event: completed\ndata: {}\n\n") }
        _ = try await collect(stub, .regenerate(turnId: 7, realtimeImage: true))
        _ = try await collect(stub, .edit(turnId: 5, userInput: "  고친 입력\n", realtimeImage: false))
        _ = try await collect(stub, .reconnect(generationId: "gen-1"))
        let requests = stub.requests
        #expect(
            requests.map { $0.url?.path() } == [
                "/api/v1/chats/chat-1/turns/regenerate/stream",
                "/api/v1/chats/chat-1/turns/edit/stream",
                "/api/v1/chats/chat-1/generations/gen-1/stream",
            ]
        )
        #expect(requests.map(\.httpMethod) == ["POST", "POST", "GET"])
        let edit = try #require(requests[1].httpBody.flatMap { String(data: $0, encoding: .utf8) })
        #expect(edit.contains(#""userSource":"typed""#))
        #expect(edit.contains(#""userInput":"고친 입력""#))
        #expect(requests[2].httpBody == nil)
    }

    @Test("이벤트를 도착 순서대로 넘기고 completed에서 끝낸다")
    func eventsInOrder() async throws {
        let stub = HTTPStub { _ in
            Self.sse(
                """
                event: started\ndata: {"generationId":"g"}\n\n\
                event: token\ndata: {"text":"검"}\n\n\
                event: character_image\ndata: {"name":"서린","imageUrl":"https://cdn.manyak.app/a.webp"}\n\n\
                event: token\ndata: 사\n\n\
                event: completed\ndata: {}\n\n\
                event: token\ndata: 끝 뒤\n\n
                """
            )
        }
        let (end, events) = try await collect(stub)
        #expect(end == .completed)
        #expect(
            events == [
                .started(generationId: "g"), .token("검"),
                .characterImage(name: "서린", url: "https://cdn.manyak.app/a.webp"), .token("사"),
            ]
        )
    }

    @Test("error는 명시적 실패, 끝 이벤트 없는 EOF는 끊김이다")
    func failedAndDropped() async throws {
        let failed = HTTPStub { _ in Self.sse("event: error\ndata: {\"code\":\"AI_STREAM_FAILED\"}\n\n") }
        #expect(try await collect(failed).0 == .failed)
        let dropped = HTTPStub { _ in Self.sse("event: started\ndata: {}\n\nevent: completed\ndata: {}\n") }
        #expect(try await collect(dropped).0 == .dropped)
    }

    @Test("오류 상태는 상태와 함께 시작 거절이고 2xx인데 SSE가 아니면 상태 없이 거절이다")
    func rejections() async throws {
        let conflict = HTTPStub { _ in .json(#"{"code":"CHAT_TURN_STALE"}"#, status: 409) }
        #expect(
            try await collect(conflict).0
                == .rejected(status: 409, error: .server(status: 409, code: "CHAT_TURN_STALE", requestId: nil))
        )
        let shortage = HTTPStub { _ in .json("{}", status: 402) }
        #expect(
            try await collect(shortage).0
                == .rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))
        )
        let suspended = HTTPStub { _ in .json("{}", status: 403) }
        #expect(try await collect(suspended).0 == .rejected(status: 403, error: .accountSuspended))
        let json = HTTPStub { _ in .json("{}") }
        #expect(try await collect(json).0 == .rejected(status: nil, error: .serialization))
    }

    @Test("응답 전 네트워크 실패는 서버 수신 여부를 모르는 결과다")
    func unreachable() async throws {
        let stub = HTTPStub { _ in throw URLError(.networkConnectionLost) }
        #expect(try await collect(stub).0 == .unreachable)
    }

    @Test("청크 사이에 새 바이트가 60초 동안 없으면 끊고 그 전에 온 바이트는 기다림을 늘린다")
    func idleTimeout() async throws {
        let (chunks, feed) = AsyncStream<Data>.makeStream()
        let stub = HTTPStub { _ in
            HTTPStub.Response(headers: ["Content-Type": "text/event-stream"], chunks: chunks)
        }
        let received = Mutex<[ChatStreamEvent]>([])
        let api = ChatStreamAPI(client: makeAuthorizedClient(stub), clock: clock, listChanges: listChanges)
        let streaming = Task {
            try await api.stream(chatId: "chat-1", .reconnect(generationId: "g")) { event in
                received.withLock { $0.append(event) }
            }
        }
        try #require(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(50))
        feed.yield(Data("event: token\ndata: 가\n\n".utf8))
        try #require(await waitUntil { received.withLock { $0 } == [.token("가")] })
        clock.advance(by: .seconds(20))
        // 마지막 바이트에서 아직 60초가 지나지 않아 남은 시간만큼 다시 잡니다.
        try #require(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(40))
        #expect(try await streaming.value == .dropped)
        feed.finish()
    }

    @Test("호출한 작업이 취소되면 결과 대신 취소를 던진다")
    func cancellation() async throws {
        let (chunks, feed) = AsyncStream<Data>.makeStream()
        let stub = HTTPStub { _ in
            HTTPStub.Response(headers: ["Content-Type": "text/event-stream"], chunks: chunks)
        }
        let api = ChatStreamAPI(client: makeAuthorizedClient(stub), clock: clock, listChanges: listChanges)
        let streaming = Task {
            try await api.stream(chatId: "chat-1", .reconnect(generationId: "g")) { _ in }
        }
        try #require(await waitUntil { clock.pendingSleepCount == 1 })
        streaming.cancel()
        await #expect(throws: CancellationError.self) { try await streaming.value }
        feed.finish()
    }

    @Test("이벤트를 넘기는 동안 취소되면 버퍼에 남은 completed가 있어도 완료가 아니라 취소다")
    func cancelledWhileHandlingEvent() async throws {
        let stub = HTTPStub { _ in
            Self.sse("event: token\ndata: 가\n\nevent: completed\ndata: {}\n\n")
        }
        let api = ChatStreamAPI(client: makeAuthorizedClient(stub), clock: clock, listChanges: listChanges)
        let handle = Mutex<Task<ChatStreamEnd, any Error>?>(nil)
        let (started, start) = AsyncStream<Void>.makeStream()
        let streaming = Task {
            for await _ in started { break }
            return try await api.stream(chatId: "chat-1", .reconnect(generationId: "g")) { _ in
                handle.withLock { $0?.cancel() }
            }
        }
        handle.withLock { $0 = streaming }
        start.yield()
        await #expect(throws: CancellationError.self) { try await streaming.value }
    }
}
