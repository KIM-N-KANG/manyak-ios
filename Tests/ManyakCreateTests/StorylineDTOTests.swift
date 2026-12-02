import Foundation
import ManyakAnalytics
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@Suite("스토리라인 요청과 응답")
struct StorylineDTOTests {
    @Test("생성 본문은 비운 이름, 성별과 첫 생성의 부모를 빼고 배열과 재생성 여부는 보낸다")
    func encodesRequest() throws {
        let data = try JSONEncoder().encode(GenerationRequestDTO(Fixture.command))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["parentCreationId"] == nil)
        #expect(json["isRegenerated"] as? Bool == false)
        #expect(json["customGenreTags"] as? [String] == [])
        let supporting = try #require(json["supportingCharacters"] as? [[String: Any]])
        #expect(supporting.first?["name"] == nil)
        #expect(supporting.first?["gender"] == nil)
        #expect(supporting.first?["customTags"] as? [String] == [])
        let protagonist = try #require(json["protagonist"] as? [String: Any])
        #expect(protagonist["gender"] as? String == "FEMALE")

        let regenerated = try JSONEncoder().encode(GenerationRequestDTO(Fixture.command.regenerated(requestId: "r2")))
        let next = try #require(try JSONSerialization.jsonObject(with: regenerated) as? [String: Any])
        #expect(next["parentCreationId"] as? String == "r1")
        #expect(next["isRegenerated"] as? Bool == true)
    }

    @Test("복구 조회는 단계와 상태로 결과를 가르고 결과 없는 완료와 모르는 값은 해석 실패다")
    func decodesStatus() throws {
        func status(_ json: String) throws -> CreationRequestStatus? {
            try JSONDecoder().decode(CreationStatusDTO.self, from: Data(json.utf8)).status
        }
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"PENDING","result":null}"#) == .pending)
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"FAILED"}"#) == .failed)
        #expect(
            try status(
                #"{"stage":"STORYLINE_GENERATION","status":"COMPLETED","result":{"simpleCreationId":3,"selectedTags":{},"storylines":[{"id":9,"storyline":"s","recommendedInfos":[{"id":1,"text":"t"}]}]}}"#
            )
                == .storylines(
                    StorylineGeneration(
                        simpleCreationId: 3,
                        storylines: [.init(id: 9, storyline: "s", recommendedInfos: [.init(id: 1, text: "t")])]
                    )
                )
        )
        #expect(
            try status(#"{"stage":"STORY_COMPLETION","status":"COMPLETED","result":{"id":"st","title":null}}"#)
                == .story(id: "st", title: "")
        )
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"COMPLETED","result":null}"#) == nil)
        #expect(try status(#"{"stage":"OTHER","status":"COMPLETED","result":{}}"#) == nil)
    }

    @Test("기기 기록의 요청과 진행은 빠진 키를 기본값으로 읽는다")
    func decodesRecordDefaults() throws {
        let command = try JSONDecoder().decode(
            StorylineGenerationCommand.self,
            from: Data(#"{"requestId":"r","protagonist":{}}"#.utf8)
        )
        #expect(command.genreTagIds.isEmpty)
        #expect(command.supportingCharacters.isEmpty)
        #expect(!command.isRegenerated)
        let progress = try JSONDecoder().decode(CreationProgress.self, from: Data(#"{"visibility":"PRIVATE"}"#.utf8))
        #expect(progress == CreationProgress(visibility: "PRIVATE"))
    }
}

private typealias Fixture = StorylineTestFixture
