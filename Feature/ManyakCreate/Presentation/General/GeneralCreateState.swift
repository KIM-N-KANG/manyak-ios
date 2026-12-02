import Foundation
import ManyakCommon

/// 자르기 덮개에 띄울 이미지입니다.
public struct GeneralCropRequest: Equatable, Identifiable, Sendable {
    let slot: GeneralImageSlot
    let source: GeneralImageSource

    public var id: UUID { source.id }

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id && lhs.slot == rhs.slot }
}

/// 장르 카탈로그와 검색 상태입니다. 간편 제작 키워드 단계와 같은 규칙으로 찾습니다.
struct GeneralGenreSearch: Equatable {
    var catalog: GenreCatalog?
    var catalogFailed = false
    var query = ""
    var menuOpen = false
    var results: [Genre] = []
    var searching = false
    var showsLoading = false
    var searchFailed = false
    /// 검색 메뉴로 고른 장르입니다. 선택을 풀어도 칩으로 남습니다.
    var added: [Int64] = []
}

public struct GeneralCreateState: Equatable {
    public enum Phase: Equatable {
        case loading
        /// 카드로 이어서 연 초안을 읽지 못했습니다.
        case loadFailed
        case editing
    }

    /// 등록 진행입니다. 검수 결과 조회와 그 뒤 처리는 아직 없습니다.
    public enum Submission: Equatable, Sendable {
        case idle
        case submitting
        /// 접수되어 검토 중입니다. 입력과 저장을 잠급니다.
        case reviewing(submissionId: String)
        /// 응답을 받지 못해 접수됐는지 모릅니다. 자동으로 다시 보내지 않고 입력을 잠급니다.
        case uncertain
        /// 접수됐지만 기기에 접수를 남기지 못했습니다. 남기기만 다시 시도합니다.
        case acceptanceFailed(submissionId: String)

        var locksInput: Bool { self != .idle }
    }

    public internal(set) var phase = Phase.loading
    public internal(set) var form = GeneralStoryForm()
    public internal(set) var tab = GeneralTab.profile
    public internal(set) var selectedStartId: String
    /// 접은 반복 항목 ID입니다. 탭과 시작 상황을 옮겨도 유지합니다.
    public internal(set) var collapsed: Set<String> = []
    /// 한 번이라도 초점이 떠난 칸입니다. 첫 등록 시도 전에는 이 칸의 최소 길이와 이름 중복 오류만 보입니다.
    var touched: Set<GeneralFieldTarget> = []
    /// 등록을 한 번 눌렀습니다. 그 뒤로는 모든 오류를 입력마다 갱신해 보입니다.
    var validated = false
    /// 지금 보이는 오류입니다.
    public internal(set) var errors: [GeneralFieldTarget: GeneralErrorReason] = [:]
    var genre = GeneralGenreSearch()
    public internal(set) var uploading: Set<GeneralImageSlot> = []
    /// 형식이나 크기가 맞지 않아 칸 아래 안내를 보이는 자리입니다.
    public internal(set) var invalidImages: Set<GeneralImageSlot> = []
    public internal(set) var cropping: GeneralCropRequest?
    public internal(set) var draftSave = DraftSaveState()
    /// 마지막으로 저장한 입력입니다. 저장한 적이 없으면 `nil`입니다.
    var savedForm: GeneralStoryForm?
    public internal(set) var submission = Submission.idle
    /// 지우기 전에 확인하는 항목입니다.
    public internal(set) var pendingRemoval: GeneralItemRef?
    /// 첫 오류 칸으로 스크롤할 요청입니다. 같은 칸이어도 누를 때마다 바뀌도록 순번을 둡니다.
    public internal(set) var scrollRequest: GeneralScrollRequest?

    init(form: GeneralStoryForm = GeneralStoryForm()) {
        self.form = form
        selectedStartId = form.startSettings.first?.id ?? ""
    }

    var isEditable: Bool { phase == .editing && !submission.locksInput }

    var canSaveDraft: Bool {
        isEditable && uploading.isEmpty && form.hasInput && draftSave.status == .idle
    }

    var canRegister: Bool { isEditable && uploading.isEmpty }

    /// 탭을 옮길 수 있는지입니다. 보내는 중과 검토 중에는 막고, 결과를 모를 때는 입력을 둘러볼 수 있게 둡니다.
    var canChangeTab: Bool {
        switch submission {
        case .submitting, .reviewing: false
        case .idle, .uncertain, .acceptanceFailed: phase == .editing
        }
    }

    var selectedStart: GeneralStartSetting? { form.start(selectedStartId) ?? form.startSettings.first }

    /// 오류가 있는 탭입니다.
    var errorTabs: Set<GeneralTab> { Set(errors.keys.map(\.tab)) }

    /// 오류가 있는 시작 상황입니다. 다른 시작 상황의 오류는 칩을 빨갛게 그립니다.
    var errorStarts: Set<String> { Set(errors.keys.compactMap(\.startId)) }

    func error(_ target: GeneralFieldTarget) -> GeneralErrorReason? { errors[target] }

    /// 항목 안에 오류가 있으면 접혀 있어도 펼쳐 보입니다.
    func isCollapsed(_ id: String) -> Bool {
        collapsed.contains(id) && !errors.keys.contains { $0.itemId == id }
    }
}

public struct GeneralScrollRequest: Equatable, Sendable {
    public let target: GeneralFieldTarget
    let sequence: Int
}

extension GeneralCreateState: GenreSearchDisplay {
    var catalog: GenreCatalog? { genre.catalog }
    var catalogFailed: Bool { genre.catalogFailed }
    var genreQuery: String { genre.query }
    var genreMenuOpen: Bool { genre.menuOpen }
    var genreResults: [Genre] { genre.results }
    var genreSearching: Bool { genre.searching }
    var genreShowsLoading: Bool { genre.showsLoading }
    var genreSearchFailed: Bool { genre.searchFailed }
    var needsGenreReselection: Bool { false }
    var isAtGenreCap: Bool { form.genres.count >= GeneralStoryForm.genreMax }

    var genreChips: [Genre] {
        guard let catalog = genre.catalog else { return [] }
        var chips = catalog.featured
        let selected = form.genres.compactMap { name in catalog.genres.first { $0.name == name } }
        for item in genre.added.compactMap(catalog.genre) + selected where !chips.contains(item) {
            chips.append(item)
        }
        return chips
    }

    func isGenreSelected(_ id: Int64) -> Bool {
        guard let name = genre.catalog?.genre(id)?.name else { return false }
        return form.genres.contains(name)
    }
}
