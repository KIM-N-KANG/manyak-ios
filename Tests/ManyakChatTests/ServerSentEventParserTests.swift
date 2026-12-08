import Foundation
import Testing

@testable import ManyakChat

@Suite("SSE 바이트 해석")
struct ServerSentEventParserTests {
    private func events(_ chunks: [[UInt8]]) -> [ServerSentEvent] {
        var parser = ServerSentEventParser()
        return chunks.flatMap { $0.compactMap { parser.feed($0) } }
    }

    private func events(_ text: String) -> [ServerSentEvent] {
        events([Array(text.utf8)])
    }

    @Test("LF, CRLF, CR 어느 줄 끝이든 같은 이벤트를 만든다")
    func lineEndings() {
        let expected = [ServerSentEvent(name: "token", data: "가")]
        #expect(events("event: token\ndata: 가\n\n") == expected)
        #expect(events("event: token\r\ndata: 가\r\n\r\n") == expected)
        #expect(events("event: token\rdata: 가\r\r") == expected)
    }

    @Test("CR과 LF가 청크 경계에서 나뉘어도 빈 줄을 하나 더 만들지 않는다")
    func carriageReturnAcrossChunks() {
        let text = Array("event: token\r\ndata: a\r\n\r\nevent: token\r\ndata: b\r\n\r\n".utf8)
        let chunks = text.indices.map { [text[$0]] }
        #expect(events(chunks).map(\.data) == ["a", "b"])
    }

    @Test("청크 경계에서 나뉜 한글을 깨뜨리지 않는다")
    func koreanSplitAcrossChunks() throws {
        let bytes = Array("event: token\ndata: 한글\n\n".utf8)
        // "한"의 세 바이트 가운데에서 나눕니다.
        let split = try #require(bytes.firstIndex(of: 0xED)) + 1
        #expect(
            events([Array(bytes[..<split]), Array(bytes[split...])]) == [ServerSentEvent(name: "token", data: "한글")]
        )
    }

    @Test("여러 data 줄은 줄바꿈으로 잇고 콜론 뒤 공백은 하나만 지운다")
    func multipleDataLines() {
        #expect(events("event: token\ndata:  앞 공백\ndata:둘째\n\n") == [ServerSentEvent(name: "token", data: " 앞 공백\n둘째")])
    }

    @Test("주석 줄, id와 retry와 모르는 필드는 무시한다")
    func ignoresCommentsAndUnknownFields() {
        #expect(
            events(": ping\nid: 3\nretry: 10\nfoo: bar\nevent: token\ndata: a\n\n") == [
                ServerSentEvent(name: "token", data: "a")
            ]
        )
    }

    @Test("이름 없는 이벤트와 데이터 없는 이벤트는 버리고 다음 이벤트에 이름을 남기지 않는다")
    func dropsNamelessAndEmpty() {
        #expect(events("data: a\n\nevent: token\n\ndata: b\n\n").isEmpty)
    }

    @Test("첫 줄 앞의 UTF-8 BOM은 지우고 상한을 넘는 줄은 그 줄만 버린다")
    func bomAndLongLine() {
        #expect(
            events([[0xEF, 0xBB, 0xBF] + Array("event: token\ndata: a\n\n".utf8)]) == [
                ServerSentEvent(name: "token", data: "a")
            ]
        )
        let long = "data: " + String(repeating: "x", count: ServerSentEventParser.maxLineBytes)
        #expect(events("event: token\n\(long)\ndata: b\n\n") == [ServerSentEvent(name: "token", data: "b")])
    }

    @Test("빈 줄 없이 끝난 덜 끝난 이벤트는 넘기지 않는다")
    func dropsUnfinishedEvent() {
        #expect(events("event: completed\ndata: {}\n").isEmpty)
    }
}

@Suite("채팅 스트림 이벤트 해석")
struct DecodedChatStreamEventTests {
    private func decode(_ name: String, _ data: String) -> DecodedChatStreamEvent {
        DecodedChatStreamEvent(ServerSentEvent(name: name, data: data))
    }

    @Test("token은 JSON 객체의 text, JSON이 아니면 원문이고 그 밖의 JSON 값은 버린다")
    func token() {
        #expect(decode("token", #"{"text":"검"}"#) == .event(.token("검")))
        #expect(decode("token", "평문 조각") == .event(.token("평문 조각")))
        #expect(decode("token", #"{"other":1}"#) == .ignored)
        #expect(decode("token", "123") == .ignored)
        #expect(decode("token", #""따옴표""#) == .ignored)
    }

    @Test("character_image는 이름과 주소가 모두 비지 않은 문자열일 때만 이미지 조각이다")
    func characterImage() {
        #expect(
            decode("character_image", #"{"name":"서린","imageUrl":"https://cdn.manyak.app/a.webp"}"#)
                == .event(.characterImage(name: "서린", url: "https://cdn.manyak.app/a.webp"))
        )
        #expect(decode("character_image", #"{"name":"","imageUrl":"https://cdn.manyak.app/a.webp"}"#) == .ignored)
        #expect(decode("character_image", #"{"name":"서린"}"#) == .ignored)
    }

    @Test("started는 생성 ID를 읽지 못해도 시작으로 보고, 끝 이벤트와 모르는 이벤트를 나눈다")
    func startedAndTerminal() {
        #expect(decode("started", #"{"chatId":"c","generationId":"g"}"#) == .event(.started(generationId: "g")))
        #expect(decode("started", "깨진 값") == .event(.started(generationId: nil)))
        #expect(decode("completed", #"{"turnId":3}"#) == .completed)
        #expect(decode("error", #"{"code":"AI_STREAM_FAILED"}"#) == .failed)
        #expect(decode("heartbeat", "{}") == .ignored)
    }
}
