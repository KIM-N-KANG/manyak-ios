import Foundation
import ManyakNetwork
import Testing

@testable import ManyakChat

@Suite("채팅 상세 응답")
struct ChatDetailDTOTests {
    private func decode(_ json: String) throws -> ChatDetail {
        try ServerJSON.makeDecoder().decode(ChatDetailDTO.self, from: Data(json.utf8)).entity
    }

    @Test("진행 중 생성의 세 종류를 읽고 모르는 종류는 생성이 없는 것으로 본다")
    func generatingKinds() throws {
        let edit = try decode(
            #"{"id":"c","turns":[],"generatingTurn":{"type":"EDIT","userInput":"고친 입력","targetTurnId":3,"generationId":"g"}}"#
        )
        #expect(
            edit.generatingTurn == GeneratingTurn(kind: .edit, userInput: "고친 입력", targetTurnId: 3, generationId: "g")
        )
        let regenerate = try decode(#"{"id":"c","generatingTurn":{"type":"REGENERATE","targetTurnId":2}}"#)
        #expect(regenerate.generatingTurn?.kind == .regenerate)
        let unknown = try decode(#"{"id":"c","generatingTurn":{"type":"OTHER"}}"#)
        #expect(unknown.generatingTurn == nil)
    }

    @Test("빠진 필드는 기본값이고 공백뿐인 제목과 엔딩은 없는 것으로 본다")
    func defaults() throws {
        let detail = try decode(
            #"{"id":"c","storyId":"s","storyTitle":"  ","turns":[{"id":1,"aiOutput":"응답","reachedEnding":" "}]}"#
        )
        #expect(detail.storyTitle == nil)
        #expect(!detail.hasStory)
        #expect(detail.prologue.isEmpty)
        #expect(detail.longResponse == false)
        #expect(detail.model == nil)
        #expect(detail.turns == [ChatTurn(id: 1, userInput: "", aiOutput: "응답", choices: [], reachedEnding: nil)])
    }
}
