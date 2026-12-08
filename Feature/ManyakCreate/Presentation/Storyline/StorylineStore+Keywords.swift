import Foundation
import ManyakCommon

/// 선택한 키워드 보기 시트입니다.
extension StorylineStore {
    /// 마지막으로 보낸 요청의 키워드입니다. 첫 생성이 실패해 결과가 없어도 보입니다.
    func showKeywords() {
        guard let command = lastCommand else { return }
        let ids = command.genreTagIds + ([command.protagonist] + command.supportingCharacters).flatMap(\.featureTagIds)
        if ids.allSatisfy({ sessions.tagNames[$0] != nil }) {
            dispatch(.keywordsSheetChanged(.loaded(Self.keywordGroups(command, names: sessions.tagNames))))
            return
        }
        dispatch(.keywordsSheetChanged(.loading))
        let catalog = catalog
        launch(Work.keywords, policy: .restart) { [weak self] output throws(CancellationError) in
            let tagResult = try await catalog.keywordTags()
            let genreResult = try await catalog.genres(query: "")
            guard case .success(let tagList) = tagResult, case .success(let genreCatalog) = genreResult else {
                await output.send(.keywordsSheetChanged(.failed))
                return
            }
            var names: [Int64: String] = [:]
            for tag in tagList { names[tag.id] = tag.name }
            for genre in genreCatalog.genres + genreCatalog.featured { names[genre.id] = genre.name }
            guard let merged = await self?.rememberTagNames(names) else { return }
            await output.send(.keywordsSheetChanged(.loaded(Self.keywordGroups(command, names: merged))))
        }
    }

    /// 마지막으로 보낸 요청의 장르 이름입니다. 첫 진입 안내 문구가 씁니다.
    public var tutorialGenres: [String] { CreateTutorialText.genres(of: lastCommand, names: sessions.tagNames) }

    private func rememberTagNames(_ names: [Int64: String]) -> [Int64: String] {
        sessions.rememberTagNames(names)
        return sessions.tagNames
    }
}
