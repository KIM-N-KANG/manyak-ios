import Foundation
import ManyakCommon

/// 키워드 단계의 화면 상태입니다. 입력은 `snapshot`에 두고 접기, 탭, 오류 같은 화면 값은 따로 둡니다.
public struct KeywordState: Equatable, Sendable {
    static let genreMax = 3
    static let featureMax = 3
    static let supportingMax = 5
    static let nameMax = 30
    static let customKeywordMax = 15
    static let genreQueryMax = 30

    public enum TagsLoad: Equatable, Sendable {
        case loading
        case loaded([StoryTag])
        case failed
    }

    /// 주변 인물 하나입니다. 화면 수명의 안정 ID로 접기와 삭제를 가리킵니다.
    public struct Supporting: Equatable, Sendable, Identifiable {
        public let id: Int
        public var character: KeywordCharacter
    }

    public var activeCategory: StoryTagCategory = .genre
    public var genres: [Int64] = []
    var addedGenres: [Int64] = []
    var legacyCustomGenres: [CustomKeyword] = []
    public var protagonist = KeywordCharacter()
    public var supporting: [Supporting] = [Supporting(id: 1, character: KeywordCharacter())]
    var nextSupportingId = 2
    public var collapsed: Set<Int> = []
    public var tags: TagsLoad = .loading
    public var catalog: GenreCatalog?
    var catalogFailed = false
    /// 장르 메뉴 상태입니다.
    public var genreQuery = ""
    public var genreMenuOpen = false
    public var genreResults: [Genre] = []
    var genreSearching = false
    public var genreShowsLoading = false
    var genreSearchFailed = false
    /// 이전 직접 입력 장르를 제공 장르로 맞추지 못해 다시 골라야 합니다.
    public var needsGenreReselection = false
    /// 다음이나 생성을 눌렀는데 그 탭에서 고르지 않았습니다.
    public var validationErrorCategory: StoryTagCategory?
    var hasAttemptedGenerate = false
    /// 서버가 내용을 거절해 돌아왔습니다.
    public var contentRejected = false
    public var isGenerating = false
    /// 입력이 있는 주변 인물을 지우기 전 확인 대상입니다.
    public var pendingRemoval: Int?
    /// 카드로 연 초안을 읽는 상태입니다.
    public var draftLoad: DraftLoad = .ready
    public var draftSave = DraftSaveState()
    /// 마지막으로 저장했거나 불러온 입력입니다. 처음 빈 주변 인물 하나만 있는 입력은 저장할 입력으로 보지 않습니다.
    var savedSnapshot = KeywordState.emptySnapshot
    /// 띄운 이탈 확인입니다.
    public var exitPrompt: CreateExitWarning?

    public enum DraftLoad: Equatable, Sendable {
        case ready
        case loading
        /// 헤더 아래에 오류와 다시 시도를 둡니다.
        case failed
    }

    static var emptySnapshot: KeywordDraftSnapshot {
        var snapshot = KeywordDraftSnapshot()
        snapshot.supportingCharacters = [KeywordCharacter()]
        return snapshot
    }

    var hasUnsavedChanges: Bool { snapshot != savedSnapshot }

    /// 닫기가 띄울 확인입니다. 카드로 연 초안을 아직 읽지 못했어도 저장본이 있는 것으로 봅니다.
    /// 빈 주변 인물을 늘린 것처럼 입력 없는 차이만 있으면 잃을 것이 없습니다.
    public var exitWarning: CreateExitWarning? {
        let hasSaved = savedSnapshot.hasInput || draftLoad != .ready
        let isUnsaved = hasUnsavedChanges && (hasSaved || snapshot.hasInput)
        switch (isUnsaved, hasSaved) {
        case (true, true): return .unsavedChanges
        case (true, false): return .unsavedInput
        case (false, true): return .savedDraft
        case (false, false): return nil
        }
    }

    /// 첫 진입 안내를 받을 수 있는 화면입니다. 초안을 읽는 중이거나 실패, 충돌 확인, 생성 요청 중, 입력 삭제 확인이나 이탈 확인이
    /// 떠 있으면 열지 않습니다.
    public var tutorialScreen: CreateTutorialStage? {
        let isBusy =
            draftLoad != .ready || draftSave.conflictVersion != nil || isGenerating || pendingRemoval != nil
            || exitPrompt != nil
        return isBusy ? nil : .keyword
    }

    public var canSaveDraft: Bool {
        draftLoad == .ready && !isGenerating && draftSave.status == .idle && draftSave.conflictVersion == nil
            && hasUnsavedChanges
    }

    var snapshot: KeywordDraftSnapshot {
        var snapshot = KeywordDraftSnapshot()
        snapshot.selectedGenreTagIds = genres
        snapshot.addedGenreTagIds = addedGenres
        snapshot.customGenreTags = legacyCustomGenres
        snapshot.protagonist = protagonist
        snapshot.supportingCharacters = supporting.map(\.character)
        return snapshot
    }

    func isComplete(_ category: StoryTagCategory) -> Bool {
        switch category {
        case .genre: catalog != nil && !genres.isEmpty
        case .protagonist: protagonist.featureCount > 0
        case .supportingCharacter: true
        }
    }

    /// 앞 탭을 모두 마쳐야 열립니다.
    func isUnlocked(_ category: StoryTagCategory) -> Bool {
        StoryTagCategory.allCases.prefix { $0 != category }.allSatisfy(isComplete)
    }

    /// 이름이 겹친 인물입니다. 주인공을 먼저 두고 뒤에 겹친 인물만 표시합니다. 비운 이름은 비교하지 않습니다.
    var duplicateNameIds: Set<Int> {
        var seen: Set<String> = []
        var duplicates: Set<Int> = []
        let all = [(0, protagonist.name)] + supporting.map { ($0.id, $0.character.name) }
        for (id, name) in all {
            let key = Self.nameKey(name)
            guard !key.isEmpty else { continue }
            if !seen.insert(key).inserted { duplicates.insert(id) }
        }
        return duplicates
    }

    var canGenerate: Bool { isComplete(.genre) && isComplete(.protagonist) && duplicateNameIds.isEmpty }

    /// 대표 장르 뒤에 대표 밖에서 고른 장르를 처음 고른 순서로 둡니다.
    public var genreChips: [Genre] {
        guard let catalog else { return [] }
        let featuredIds = Set(catalog.featured.map(\.id))
        var extra: [Genre] = []
        for id in addedGenres + genres where !featuredIds.contains(id) && !extra.contains(where: { $0.id == id }) {
            if let genre = catalog.genre(id) { extra.append(genre) }
        }
        return catalog.featured + extra
    }

    public func tags(for category: StoryTagCategory) -> [StoryTag] {
        guard case .loaded(let tags) = tags else { return [] }
        return tags.filter { $0.category == category }
    }

    /// NFC 정규화, 공백 제거, 소문자 변환 뒤 비교합니다.
    static func nameKey(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace }.lowercased()
    }
}
