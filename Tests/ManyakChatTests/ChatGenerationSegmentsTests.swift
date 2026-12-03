import ManyakDesignSystem
import Testing

@testable import ManyakChat

@Suite("만들고 있는 응답의 조각")
struct ChatGenerationSegmentsTests {
    private static let image = "https://cdn.manyak.app/characters/originals/a.webp"

    private func view(_ pieces: [ChatStreamPiece]) -> ChatGenerationView {
        var view = ChatGenerationView(kind: .continue, userInput: "문을 연다", realtimeImage: true)
        view.pieces = pieces
        return view
    }

    @Test("이미지 앞뒤 빈 줄이 남은 진행 조각은 확정 본문과 같은 조각이 된다")
    func matchesConfirmedPassage() {
        let streamed = view([
            .text("서린이 고개를 들었다.\n\n"),
            .image(name: "서린", url: Self.image),
            .text("\n\n서린: 누가 왔어?\n\n복도가 조용해졌다."),
        ])
        let confirmed = "서린이 고개를 들었다.\n\n[[\(Self.image)]]\n\n서린: 누가 왔어?\n\n복도가 조용해졌다."
        #expect(streamed.segments == ManyakPassage.segments(confirmed))
    }

    @Test("이미지로 시작하는 응답도 확정 본문과 같은 조각이 된다")
    func startsWithImage() {
        let streamed = view([.image(name: "서린", url: Self.image), .text("\n\n서린: 누가 왔어?")])
        #expect(streamed.segments == ManyakPassage.segments("[[\(Self.image)]]\n\n서린: 누가 왔어?"))
    }

    @Test("끝의 줄바꿈은 다음 글자가 오기 전에는 빈 줄로 그리지 않는다")
    func trailingBreakWaitsForText() {
        #expect(view([.text("서린이 고개를 들었다.\n\n")]).segments == [.text("서린이 고개를 들었다.")])
        #expect(view([.text("\n\n")]).segments.isEmpty)
        #expect(
            view([.text("서린이 고개를 들었다.\n\n복도가")]).segments == [.text("서린이 고개를 들었다.\n\n복도가")]
        )
    }
}
