import Testing

@testable import ManyakDesignSystem

@Suite("본문 이미지 마커")
struct ManyakPassageTests {
    private let character = "https://cdn.manyak.app/characters/originals/a.webp"
    private let scene = "https://cdn.manyak.app/scenes/originals/s.webp"

    @Test("마커가 없으면 본문 하나이고 빈 본문은 조각이 없다")
    func plainText() {
        #expect(ManyakPassage.segments("그냥 글") == [.text("그냥 글")])
        #expect(ManyakPassage.segments("").isEmpty)
    }

    @Test("인물 마커는 빈 줄 뒤 이름 라벨이 있어야 하고 대사 줄은 다음 글에 남는다")
    func characterMarker() {
        let content = "앞 글\n[[\(character)]]\n\n서린: 안녕\n뒤 글"
        #expect(
            ManyakPassage.segments(content) == [
                .text("앞 글"), .characterImage(name: "서린", url: character), .text("서린: 안녕\n뒤 글"),
            ]
        )
    }

    @Test("빈 줄이나 이름 라벨이 없으면 마커 줄을 평문으로 남긴다")
    func invalidCharacterMarker() {
        let noBlank = "[[\(character)]]\n서린: 안녕"
        #expect(ManyakPassage.segments(noBlank) == [.text(noBlank)])
        let noLabel = "[[\(character)]]\n\n그냥 문장"
        #expect(ManyakPassage.segments(noLabel) == [.text(noLabel)])
        let url = "시간: 12:30"
        #expect(ManyakPassage.speakerName(Array(url), from: 0) == "시간")
    }

    @Test("장면 마커는 줄 하나로 성립하고 뒤따르는 빈 줄을 흡수한다")
    func sceneMarker() {
        let content = "앞 글\n\n[[\(scene)]]\n\n뒤 글"
        #expect(ManyakPassage.segments(content) == [.text("앞 글"), .sceneImage(url: scene), .text("뒤 글")])
    }

    @Test("허용하지 않은 주소의 마커는 평문이다")
    func disallowedHost() {
        let content = "[[https://evil.example.com/characters/originals/a.webp]]\n\n서린: 안녕"
        #expect(ManyakPassage.segments(content) == [.text(content)])
    }

    @Test("CRLF 줄바꿈도 같은 규칙으로 읽는다")
    func crlf() {
        let content = "[[\(scene)]]\r\n뒤 글"
        #expect(ManyakPassage.segments(content) == [.sceneImage(url: scene), .text("뒤 글")])
    }
}
