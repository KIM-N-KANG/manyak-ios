import Foundation
import ManyakCommon

/// 자르기 시트에 띄울 이미지입니다.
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

/// 일반 제작 폼을 연 목적입니다.
public enum GeneralFormEntry: Hashable, Sendable {
    /// 새 제작이나 제작 탭 카드로 이어서 연 서버 초안입니다.
    case create(draftId: String, resume: Bool)
    /// 반려되거나 실패한 신규 제출본을 고쳐 다시 등록합니다.
    case resubmission(submissionId: String)
    /// 소유 스토리를 수정합니다.
    case edit(storyId: String)
}

/// 화면 문구와 버튼을 고르는 폼 종류입니다.
public enum GeneralFormMode: Equatable, Sendable {
    case create, resubmission, edit
}

/// 반려나 실패를 알리는 폼 위 안내입니다.
public struct GeneralReviewNotice: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case rejected, failed
    }

    public let kind: Kind
    let hasImageErrors: Bool
}

public struct GeneralCreateState: Equatable {
    public enum Phase: Equatable {
        case loading
        /// 카드로 이어서 연 초안을 읽지 못했습니다.
        case loadFailed
        case editing
    }

    /// 등록, 재제출과 수정의 진행입니다.
    public enum Submission: Equatable, Sendable {
        case idle
        case submitting
        /// 접수되어 검토 중입니다. 입력과 저장을 잠급니다. 수정 폼을 열 때 이미 검토 중이어도 이 값입니다.
        case reviewing(submissionId: String)
        /// 응답을 받지 못해 접수됐는지 모릅니다. 자동으로 다시 보내지 않고 입력을 잠급니다.
        case uncertain
        /// 접수됐지만 기기에 접수를 남기지 못했습니다. 남기기만 다시 시도합니다.
        case acceptanceFailed(submissionId: String)

        var locksInput: Bool { self != .idle }
    }

    public internal(set) var mode = GeneralFormMode.create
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
    /// 수정 폼을 연 시점의 기준입니다. 수정이 아니면 `nil`입니다.
    var editBase: GeneralEditBase?
    /// 반려나 실패 안내입니다. 다시 접수되면 내립니다.
    public internal(set) var reviewNotice: GeneralReviewNotice?
    /// 반려와 실패 사유입니다. 고친 칸의 사유는 내립니다.
    var reviewReasons = GeneralReviewReasons()
    /// 사유를 받은 때의 입력입니다. 칸마다 이 값과 비교해 고쳤는지 봅니다.
    var reviewForm: GeneralStoryForm?
    /// 신규 등록이 이 화면에서 반려되거나 실패한 제출본입니다. 다음 등록은 새로 만들지 않고 이 제출본을 다시 보냅니다.
    var resubmissionId: String?
    /// 띄운 이탈 확인입니다.
    public internal(set) var exitPrompt: CreateExitWarning?
    /// 첫 오류 칸으로 스크롤할 요청입니다. 같은 칸이어도 누를 때마다 바뀌도록 순번을 둡니다.
    public internal(set) var scrollRequest: GeneralScrollRequest?

    init(form: GeneralStoryForm = GeneralStoryForm()) {
        self.form = form
        selectedStartId = form.startSettings.first?.id ?? ""
    }

    var isEditable: Bool { phase == .editing && !submission.locksInput }

    var canSaveDraft: Bool {
        mode == .create && isEditable && uploading.isEmpty && form.hasInput && draftSave.status == .idle
    }

    var canRegister: Bool { isEditable && uploading.isEmpty }

    /// 탭을 옮길 수 있는지입니다. 보내는 중과 신규 검토 중에는 막고, 결과를 모를 때와 수정 검토 중에는 입력을 둘러볼 수 있게 둡니다.
    var canChangeTab: Bool {
        switch submission {
        case .submitting: false
        case .reviewing: mode == .edit && phase == .editing
        case .idle, .uncertain, .acceptanceFailed: phase == .editing
        }
    }

    /// 닫기가 띄울 확인입니다. 이미지 업로드나 쓰기 요청이 진행 중이면 입력이 없어도 확인합니다.
    /// 수정은 접수돼 검토 중이면 바꾼 내용이 이미 서버에 있어 잃을 것이 없습니다. 접수를 모르면 확인합니다.
    public var exitWarning: CreateExitWarning? {
        let isWriting = !uploading.isEmpty || submission == .submitting || draftSave.status == .saving
        if mode == .edit {
            let isChanged = editBase.map { $0.originalForm != form } ?? false
            let isAccepted = if case .reviewing = submission { true } else { false }
            return isWriting || (isChanged && !isAccepted) ? .unsavedEdit : nil
        }
        let isSent = submission != .idle && submission != .submitting
        let isSubmitted = isSent || reviewForm != nil
        if let reviewForm, reviewForm != form { return .editedSubmission }
        if isSubmitted { return .submitted }
        if let savedForm { return savedForm == form ? .savedDraft : .unsavedChanges }
        if form.hasInput { return .unsavedInput }
        return isWriting ? .writing : nil
    }

    var selectedStart: GeneralStartSetting? { form.start(selectedStartId) ?? form.startSettings.first }

    /// 오류가 있는 탭입니다. 칸에 붙이지 못한 검수 사유의 탭도 넣습니다.
    var errorTabs: Set<GeneralTab> { Set(errors.keys.map(\.tab)).union(reviewReasons.tabs) }

    /// 칸에 붙이지 못해 안내에 목록으로 보이는 검수 사유입니다.
    var reviewNotes: [GeneralReviewReasons.Note] { reviewNotice == nil ? [] : reviewReasons.notes }

    /// 수정 폼에서 검토 중이라 입력을 잠갔는지입니다.
    var isEditUnderReview: Bool {
        if mode == .edit, case .reviewing = submission { true } else { false }
    }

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
