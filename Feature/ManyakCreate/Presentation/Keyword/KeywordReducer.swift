import Foundation

extension KeywordState {
    func character(_ target: KeywordTarget) -> KeywordCharacter? {
        switch target {
        case .protagonist: protagonist
        case .supporting(let id): supporting.first { $0.id == id }?.character
        }
    }

    var allTags: [StoryTag] {
        guard case .loaded(let tags) = tags else { return [] }
        return tags
    }

    var hasDuplicateName: Bool { !duplicateNameIds.isEmpty }

    /// 생성을 한 번 누른 뒤 이름이 겹치면 하단에도 알립니다.
    var showsDuplicateFooterError: Bool { hasAttemptedGenerate && hasDuplicateName }

    /// 하단 버튼 위 오류 문구입니다. 키워드를 불러오지 못했으면 버튼과 함께 두지 않습니다.
    var footerError: KeywordFooterError? {
        if case .failed = tags { return nil }
        if validationErrorCategory == activeCategory { return .selectKeyword }
        if showsDuplicateFooterError { return .duplicateName }
        if contentRejected { return .contentRejected }
        return nil
    }

    var isFooterEnabled: Bool {
        if case .failed = tags { return false }
        return true
    }

    func isAtSelectionCap(_ target: KeywordTarget) -> Bool {
        (character(target)?.featureCount ?? 0) >= Self.featureMax
    }

    var isAtGenreCap: Bool { genres.count >= Self.genreMax }

    mutating func update(_ target: KeywordTarget, _ change: (inout KeywordCharacter) -> Void) {
        switch target {
        case .protagonist:
            change(&protagonist)
        case .supporting(let id):
            guard let index = supporting.firstIndex(where: { $0.id == id }) else { return }
            change(&supporting[index].character)
        }
    }

    /// 다시 고른 키워드로 탭을 마치면 그 탭의 오류를 지웁니다.
    mutating func clearValidationIfComplete() {
        if let category = validationErrorCategory, isComplete(category) { validationErrorCategory = nil }
    }
}

public enum KeywordFooterError: Equatable, Sendable {
    case selectKeyword
    case duplicateName
    case contentRejected
}

/// 키워드 단계의 순수 상태 전이입니다.
enum KeywordReducer {
    static func reduce(_ state: KeywordState, _ event: KeywordEvent) -> KeywordState {
        var state = state
        switch event {
        case .tagsLoading:
            state.tags = .loading
        case .tagsLoaded(let tags):
            state.tags = tags.map(KeywordState.TagsLoad.loaded) ?? .failed
        case .catalogLoaded(let catalog):
            if let catalog {
                state.catalog = catalog
                state.catalogFailed = false
                // 대표 밖에서 고른 장르가 카탈로그에 없으면 지우고 다시 고르게 합니다.
                let known = state.genres.filter(catalog.contains)
                if known.count != state.genres.count { state.needsGenreReselection = true }
                state.genres = Array(known.prefix(KeywordState.genreMax))
                // 불러온 초안의 기준도 같이 걸러야 걸러진 장르만으로 저장할 것이 생기지 않습니다.
                state.savedSnapshot.selectedGenreTagIds = Array(
                    state.savedSnapshot.selectedGenreTagIds.filter(catalog.contains).prefix(KeywordState.genreMax)
                )
                // 빈 검색어로 메뉴를 연 채 기다렸으면 받은 전체 목록으로 채웁니다.
                if state.genreMenuOpen, state.genreQuery.isEmpty {
                    state.genreResults = catalog.genres
                    state.genreSearching = false
                    state.genreShowsLoading = false
                    state.genreSearchFailed = false
                }
            } else {
                state.catalogFailed = true
                if state.genreMenuOpen, state.genreQuery.isEmpty {
                    state.genreSearching = false
                    state.genreSearchFailed = true
                }
            }
        case .categoryChanged(let category):
            state.activeCategory = category
            state.genreMenuOpen = false
            state.genreQuery = ""
        case .validationFailed(let category):
            state.validationErrorCategory = category
        case .exitPromptChanged(let prompt):
            state.exitPrompt = prompt
        case .genreToggled, .genreQueryChanged, .genreMenuChanged, .genreSearchLoading, .genreSearchFinished:
            reduceGenreMenu(&state, event)
        default:
            reduceCharacters(&state, event)
        }
        return state
    }

    private static func reduceGenreMenu(_ state: inout KeywordState, _ event: KeywordEvent) {
        switch event {
        case .genreToggled(let id):
            toggleGenre(&state, id)
        case .genreQueryChanged(let query):
            state.genreQuery = query
            state.genreMenuOpen = true
            state.genreSearching = true
            state.genreShowsLoading = false
            state.genreSearchFailed = false
        case .genreMenuChanged(let isOpen):
            state.genreMenuOpen = isOpen
            if !isOpen {
                state.genreSearching = false
                state.genreShowsLoading = false
            }
        case .genreSearchLoading(let query):
            if state.genreMenuOpen, state.genreSearching, state.genreQuery == query { state.genreShowsLoading = true }
        case .genreSearchFinished(let query, let results):
            guard state.genreMenuOpen, state.genreQuery == query else { break }
            state.genreSearching = false
            state.genreShowsLoading = false
            state.genreResults = results ?? []
            state.genreSearchFailed = results == nil
        default:
            break
        }
    }

    private static func reduceCharacters(_ state: inout KeywordState, _ event: KeywordEvent) {
        switch event {
        case .tagToggled(let target, let id):
            guard let character = state.character(target) else { return }
            let selected = character.selectedTagIds.contains(id)
            guard selected || !state.isAtSelectionCap(target) else { return }
            state.update(target) { character in
                if selected {
                    character.selectedTagIds.removeAll { $0 == id }
                } else {
                    character.selectedTagIds.append(id)
                }
            }
            state.clearValidationIfComplete()
        case .customToggled(let target, let index):
            guard let character = state.character(target), character.customTags.indices.contains(index) else { return }
            let selected = character.customTags[index].selected
            guard selected || !state.isAtSelectionCap(target) else { return }
            state.update(target) { $0.customTags[index].selected.toggle() }
            state.clearValidationIfComplete()
        case .customAdded(let target, let name):
            guard !state.isAtSelectionCap(target) else { return }
            state.update(target) { $0.customTags.append(CustomKeyword(name: name, selected: true)) }
            state.clearValidationIfComplete()
        case .nameChanged(let target, let name):
            state.update(target) { $0.name = name }
        case .genderChanged(let target, let gender):
            state.update(target) { $0.gender = gender }
        default:
            reduceSupporting(&state, event)
        }
    }

    private static func reduceSupporting(_ state: inout KeywordState, _ event: KeywordEvent) {
        switch event {
        case .supportingAdded:
            guard state.supporting.count < KeywordState.supportingMax else { return }
            state.supporting.append(.init(id: state.nextSupportingId, character: KeywordCharacter()))
            state.nextSupportingId += 1
        case .removalRequested(let id):
            state.pendingRemoval = id
        case .supportingRemoved(let id):
            state.supporting.removeAll { $0.id == id }
            state.collapsed.remove(id)
            if state.pendingRemoval == id { state.pendingRemoval = nil }
        case .collapseToggled(let id):
            if state.collapsed.contains(id) { state.collapsed.remove(id) } else { state.collapsed.insert(id) }
        case .generateAttempted:
            state.hasAttemptedGenerate = true
        case .generationStarted:
            state.isGenerating = true
            state.contentRejected = false
        case .rejectedInputRestored(let snapshot):
            fill(&state, snapshot)
            state.contentRejected = true
        case .draftRestored(let snapshot):
            fill(&state, snapshot)
            state.addedGenres = snapshot.addedGenreTagIds
            state.draftLoad = .ready
            state.savedSnapshot = state.snapshot
        case .draftLoadChanged(let load):
            state.draftLoad = load
        case .draftSaved(let snapshot):
            state.savedSnapshot = snapshot
        case .draftSaveChanged(let draftSave):
            state.draftSave = draftSave
        default:
            break
        }
    }

    private static func fill(_ state: inout KeywordState, _ snapshot: KeywordDraftSnapshot) {
        state.genres = snapshot.selectedGenreTagIds
        if let catalog = state.catalog {
            let known = state.genres.filter(catalog.contains)
            if known.count != state.genres.count { state.needsGenreReselection = true }
            state.genres = Array(known.prefix(KeywordState.genreMax))
        }
        state.legacyCustomGenres = snapshot.customGenreTags
        state.protagonist = snapshot.protagonist
        state.supporting = snapshot.supportingCharacters.enumerated().map { index, character in
            KeywordState.Supporting(id: index + 1, character: character)
        }
        state.nextSupportingId = snapshot.supportingCharacters.count + 1
        state.collapsed = []
        state.activeCategory = .genre
    }

    /// 칩과 검색 결과가 같은 선택을 씁니다. 대표 밖 장르는 처음 고른 순서로 칩 뒤에 남습니다.
    private static func toggleGenre(_ state: inout KeywordState, _ id: Int64) {
        guard let catalog = state.catalog, catalog.contains(id) else { return }
        if let index = state.genres.firstIndex(of: id) {
            state.genres.remove(at: index)
        } else {
            guard !state.isAtGenreCap else { return }
            state.genres.append(id)
            let featured = catalog.featured.contains { $0.id == id }
            if !featured, !state.addedGenres.contains(id) { state.addedGenres.append(id) }
            state.needsGenreReselection = false
        }
        state.genreQuery = ""
        state.genreMenuOpen = false
        state.genreSearching = false
        state.genreShowsLoading = false
        state.clearValidationIfComplete()
    }
}
