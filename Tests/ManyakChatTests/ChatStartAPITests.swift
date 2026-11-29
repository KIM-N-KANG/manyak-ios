import Foundation
import ManyakNetwork
import Testing

@testable import ManyakChat

@Suite("채팅 시작 요청")
struct ChatStartAPITests {
    @Test("고르지 않은 시작 상황과 페르소나는 키를 보내지 않는다")
    func omitsNilKeys() throws {
        let encoder = ServerJSON.makeEncoder()
        let bare =
            try JSONSerialization.jsonObject(
                with: encoder.encode(ChatStartBody(storyId: "s1", startSettingId: nil, personaId: nil))
            ) as? [String: String]
        #expect(bare == ["storyId": "s1"])
        let full =
            try JSONSerialization.jsonObject(
                with: encoder.encode(ChatStartBody(storyId: "s1", startSettingId: "a", personaId: "p"))
            ) as? [String: String]
        #expect(full == ["storyId": "s1", "startSettingId": "a", "personaId": "p"])
    }
}
