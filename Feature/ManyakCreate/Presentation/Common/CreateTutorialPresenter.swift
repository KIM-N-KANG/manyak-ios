import ManyakCommon
import ManyakDesignSystem
import SwiftUI

extension View {
    /// 간편 제작 화면의 첫 진입 안내입니다. 앱이 활성인 동안 화면 조건을 안내 절차에 넘기고, 열린 단계를 대화창으로 띄웁니다.
    ///
    /// - Parameters:
    ///   - stage: 이 화면이 받는 단계입니다.
    ///   - screen: 지금 이 화면이 안내를 받을 수 있으면 그 단계, 아니면 `nil`입니다. 화면이 띄운 시트도 여기서 막습니다.
    ///   - genres: 스토리라인 단계 문구에 넣을 장르 이름입니다. 단계가 열릴 때 읽습니다.
    func createTutorial(
        _ tutorial: CreateTutorialController,
        stage: CreateTutorialStage,
        screen: CreateTutorialStage?,
        genres: @escaping () -> [String] = { [] }
    ) -> some View {
        modifier(CreateTutorialPresenter(tutorial: tutorial, stage: stage, screen: screen, genres: genres))
    }
}

private struct CreateTutorialPresenter: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    let tutorial: CreateTutorialController
    let stage: CreateTutorialStage
    let screen: CreateTutorialStage?
    let genres: () -> [String]

    func body(content: Content) -> some View {
        let available = scenePhase == .active ? screen : nil
        content
            // 조건이 바뀌면 작업이 취소되어 기다리던 단계를 열지 않습니다.
            .task(id: available) { await tutorial.drive(screen: available) }
            .manyakTutorialDialog(
                tutorial.stage.flatMap { CreateTutorialText.content(for: $0, genres: genres()) },
                isExpected: tutorial.expectsDialog(at: stage),
                onPrimary: { tutorial.primary() },
                onSecondary: { tutorial.secondary() }
            )
    }
}

/// 간편 제작 화면이 여는 안내 단계의 문구입니다. 완성 중 단계는 제작 탭이 가집니다.
enum CreateTutorialText {
    static func content(for stage: CreateTutorialStage, genres: [String]) -> ManyakTutorialDialogContent? {
        let confirm = CreateText.text("create_tutorial_confirm")
        return switch stage {
        case .intro:
            ManyakTutorialDialogContent(
                message: CreateText.text("create_tutorial_intro"),
                primary: CreateText.text("create_tutorial_start"),
                secondary: CreateText.text("create_tutorial_skip")
            )
        case .keyword:
            ManyakTutorialDialogContent(message: CreateText.text("create_tutorial_keyword"), primary: confirm)
        case .storyline:
            ManyakTutorialDialogContent(message: storylineMessage(genres: genres), primary: confirm)
        case .additionalInfo:
            ManyakTutorialDialogContent(message: CreateText.text("create_tutorial_additional_info"), primary: confirm)
        case .completing:
            nil
        }
    }

    /// 요청의 장르 이름입니다. 이름을 모르는 장르는 빠지고 직접 넣은 장르는 뒤에 둡니다.
    static func genres(of command: StorylineGenerationCommand?, names: [Int64: String]) -> [String] {
        guard let command else { return [] }
        return command.genreTagIds.compactMap { names[$0] } + command.customGenreTags
    }

    /// "로맨스, 판타지로 만든 스토리라인 3개예요."처럼 고른 장르를 넣습니다. 장르를 모르면 "장르로"입니다.
    static func storylineMessage(genres: [String]) -> String {
        let names =
            genres.isEmpty
            ? CreateText.text("create_tutorial_storyline_genre_fallback") : genres.joined(separator: ", ")
        return CreateText.format("create_tutorial_storyline", names + directionParticle(after: names))
    }

    /// 방향을 나타내는 조사입니다. 받침이 없거나 ㄹ 받침인 한글, 한글이 아닌 글자 뒤에는 "로", 그 밖의 받침 뒤에는 "으로"입니다.
    static func directionParticle(after word: String) -> String {
        guard let last = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return "로" }
        let finalConsonant = (last.value - 0xAC00) % 28
        return finalConsonant == 0 || finalConsonant == 8 ? "로" : "으로"
    }
}
