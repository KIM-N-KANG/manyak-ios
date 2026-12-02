import Foundation
import ManyakNetwork
import Testing

@testable import ManyakChat

@Suite("채팅 설정 저장")
struct ChatSettingsDataTests {
    @Test("응답 설정 변경은 바꾼 필드 하나만 보내고 다른 필드의 키를 싣지 않는다")
    func patchBodyHasOneField() throws {
        let encoder = ServerJSON.makeEncoder()
        let model =
            try JSONSerialization.jsonObject(
                with: encoder.encode(ChatSettingsRequestDTO(model: "AURORA", longResponse: nil))
            ) as? NSDictionary
        #expect(model == ["model": "AURORA"])
        let long =
            try JSONSerialization.jsonObject(
                with: encoder.encode(ChatSettingsRequestDTO(model: nil, longResponse: true))
            ) as? NSDictionary
        #expect(long == ["longResponse": true])
    }

    @Test("정상 이어쓰기 누적은 기기 suite에 3에서 멈추게 센다")
    func completedTurnCountStopsAtThree() throws {
        let suite = "chat-settings-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ChatPreferencesStore(defaults: defaults)
        #expect((1...4).map { _ in store.recordCompletedTurn() } == [1, 2, 3, 3])
        #expect(defaults.integer(forKey: "chat_completed_turn_count") == 3)
    }
}
