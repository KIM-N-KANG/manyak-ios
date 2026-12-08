import Foundation
import ManyakCommon

public enum GeneralCreateEvent: Sendable {
    case opened(GeneralStoryForm, saved: Bool)
    /// 제출본이나 수정 폼을 풀어 열었습니다. 검토 중이면 잠그고, 반려나 실패면 사유를 붙입니다.
    case restored(GeneralRestoredForm, editBase: GeneralEditBase?, review: GeneralReview?)
    /// 검수가 반려나 실패로 끝났습니다. 사유 경로는 보낸 입력(`submitted`) 기준입니다.
    case reviewRejected(GeneralReview, submitted: GeneralRestoredForm, sequence: Int)
    /// 수정 전에 표지를 지웠습니다.
    case coverDeleted
    case loadFailed
    case reloading
    case catalogLoaded(GenreCatalog?)
    case tabSelected(GeneralTab)
    case edited(GeneralFieldTarget, String)
    case blurred(GeneralFieldTarget)
    case genderSet(GeneralFieldTarget, CharacterGender)
    case ratioSet(Int)
    case publicSet(Bool)
    case supportingAdded(GeneralCharacter)
    case startAdded(GeneralStartSetting)
    case endingAdded(GeneralEnding, startId: String)
    case eventAdded(GeneralMainEvent)
    case removalRequested(GeneralItemRef?)
    case removed(GeneralItemRef)
    case startSelected(String)
    case collapseToggled(String)
    case genreToggled(Genre, fromMenu: Bool)
    case genreQueryChanged(String)
    case genreMenuChanged(Bool)
    case genreSearchLoading(query: String)
    case genreSearchFinished(query: String, results: [Genre]?)
    case imagePreparing(GeneralImageSlot)
    case imagePrepared(GeneralImageSlot, GeneralImageSource?)
    case cropCancelled
    case uploadStarted(GeneralImageSlot)
    case uploadFinished(GeneralImageSlot, GeneralStoryImage?)
    case imageRemoved(GeneralImageSlot)
    case draftSaving
    case exitPromptChanged(CreateExitWarning?)
    case draftSaved(DraftSaveResult, form: GeneralStoryForm, manual: Bool)
    case draftLockEnded
    case draftConflictDismissed
    case validationFailed(GeneralFieldTarget, sequence: Int)
    case submitting
    case submitFinished(GeneralCreateState.Submission, form: GeneralStoryForm)
}

enum GeneralCreateReducer {
    // 이벤트마다 한 줄 분기라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity function_body_length
    static func reduce(_ state: GeneralCreateState, _ event: GeneralCreateEvent) -> GeneralCreateState {
        var state = state
        switch event {
        case .opened(let form, let saved):
            state.form = form
            state.savedForm = saved ? form : nil
            state.selectedStartId = form.startSettings.first?.id ?? ""
            state.phase = .editing
        case .restored(let restored, let editBase, let review):
            state.form = restored.form
            state.editBase = editBase
            state.selectedStartId = restored.form.startSettings.first?.id ?? ""
            state.phase = .editing
            if let review {
                if review.status == .pending {
                    state.submission = .reviewing(submissionId: review.submissionId)
                } else if review.canResubmit {
                    applyRejection(&state, review, submitted: restored)
                    showFirstReason(&state, sequence: 0)
                }
            }
        case .reviewRejected(let review, let submitted, let sequence):
            state.submission = .idle
            state.editBase?.sendAll = true
            if state.mode == .create {
                state.mode = .resubmission
                state.resubmissionId = review.submissionId
            }
            applyRejection(&state, review, submitted: submitted)
            showFirstReason(&state, sequence: sequence)
        case .coverDeleted:
            state.editBase?.coverDeleted()
        case .loadFailed:
            state.phase = .loadFailed
        case .reloading:
            state.phase = .loading
        case .catalogLoaded(let catalog):
            state.genre.catalog = catalog ?? state.genre.catalog
            state.genre.catalogFailed = state.genre.catalog == nil
        case .tabSelected(let tab):
            state.tab = tab
            state.genre.menuOpen = false
        case .edited(let target, let text):
            guard state.isEditable else { return state }
            state.form.setText(text, at: target)
        case .blurred(let target):
            state.touched.insert(target)
        case .genderSet(let target, let gender):
            guard state.isEditable else { return state }
            if let id = target.itemId {
                state.form.updateSupporting(id) { $0.gender = gender }
            } else {
                state.form.protagonist.gender = gender
            }
        case .ratioSet(let ratio):
            guard state.isEditable else { return state }
            state.form.descriptionRatio = min(
                max(ratio, GeneralStoryForm.ratioRange.lowerBound),
                GeneralStoryForm.ratioRange.upperBound
            )
        case .publicSet(let isPublic):
            guard state.isEditable else { return state }
            state.form.isPublic = isPublic
        case .supportingAdded(let character):
            guard state.isEditable, state.form.supporting.count < GeneralStoryForm.supportingMax else { return state }
            state.form.supporting.append(character)
        case .startAdded(let start):
            guard state.isEditable, state.form.startSettings.count < GeneralStoryForm.startMax else { return state }
            state.form.startSettings.append(start)
            state.selectedStartId = start.id
        case .endingAdded(let ending, let startId):
            guard state.isEditable else { return state }
            state.form.updateStart(startId) { start in
                if start.endings.count < GeneralStoryForm.endingMax { start.endings.append(ending) }
            }
        case .eventAdded(let event):
            guard state.isEditable, state.form.mainEvents.count < GeneralStoryForm.eventMax else { return state }
            state.form.mainEvents.append(event)
        case .removalRequested(let item):
            state.pendingRemoval = item
        case .removed(let item):
            state.pendingRemoval = nil
            guard state.isEditable else { return state }
            if case .start(let id) = item, id == state.selectedStartId,
                let index = state.form.startSettings.firstIndex(where: { $0.id == id }), index > 0
            {
                state.selectedStartId = state.form.startSettings[index - 1].id
            }
            if case .supporting(let id) = item { state.uploading.remove(.character(id)) }
            state.form.remove(item)
        case .startSelected(let id):
            state.selectedStartId = id
        case .collapseToggled(let id):
            if state.collapsed.contains(id) { state.collapsed.remove(id) } else { state.collapsed.insert(id) }
        case .genreToggled, .genreQueryChanged, .genreMenuChanged, .genreSearchLoading, .genreSearchFinished:
            reduceGenre(&state, event)
        case .imagePreparing, .imagePrepared, .cropCancelled, .uploadStarted, .uploadFinished, .imageRemoved:
            reduceImage(&state, event)
        case .draftSaving:
            state.draftSave = DraftSaveState(status: .saving)
        case .exitPromptChanged(let prompt):
            state.exitPrompt = prompt
        case .draftSaved(let result, let form, let manual):
            if case .saved = result { state.savedForm = form }
            if manual {
                state.draftSave = DraftSaveState.after(result).state
            } else if state.draftSave.status == .saving {
                state.draftSave = DraftSaveState()
            }
        case .draftLockEnded:
            if state.draftSave.status == .saved { state.draftSave = DraftSaveState() }
        case .draftConflictDismissed:
            state.draftSave.conflictVersion = nil
        case .validationFailed(let target, let sequence):
            state.validated = true
            moveTo(&state, target, sequence: sequence)
        case .submitting:
            state.validated = true
            state.submission = .submitting
        case .submitFinished(let submission, _):
            state.submission = submission
            if case .reviewing = submission {
                state.reviewNotice = nil
                state.reviewReasons = GeneralReviewReasons()
                state.reviewForm = nil
            }
        }
        return state.revalidated()
    }

    private static func moveTo(_ state: inout GeneralCreateState, _ target: GeneralFieldTarget, sequence: Int) {
        state.tab = target.tab
        state.genre.menuOpen = false
        if let startId = target.startId { state.selectedStartId = startId }
        if let itemId = target.itemId { state.collapsed.remove(itemId) }
        state.scrollRequest = GeneralScrollRequest(target: target, sequence: sequence)
    }

    /// 사유가 있는 첫 탭과 칸을 엽니다. 칸에 붙인 사유가 없으면 탭만 아는 사유의 첫 탭을 엽니다.
    private static func showFirstReason(_ state: inout GeneralCreateState, sequence: Int) {
        if let target = state.reviewReasons.first {
            moveTo(&state, target, sequence: sequence)
        } else if let tab = state.reviewReasons.notes.compactMap(\.tab).min() {
            state.tab = tab
        }
    }

    private static func applyRejection(
        _ state: inout GeneralCreateState,
        _ review: GeneralReview,
        submitted: GeneralRestoredForm
    ) {
        state.reviewNotice = GeneralReviewNotice(
            kind: review.status == .failed ? .failed : .rejected,
            hasImageErrors: !review.imageErrors.isEmpty
        )
        state.reviewReasons = GeneralReviewReasons(review, restored: submitted)
        state.reviewForm = state.form
    }

    private static func reduceGenre(_ state: inout GeneralCreateState, _ event: GeneralCreateEvent) {
        switch event {
        case .genreToggled(let genre, let fromMenu):
            guard state.isEditable, state.genre.catalog != nil else { return }
            if let index = state.form.genres.firstIndex(of: genre.name) {
                state.form.genres.remove(at: index)
            } else if state.form.genres.count < GeneralStoryForm.genreMax {
                state.form.genres.append(genre.name)
                if fromMenu, !state.genre.added.contains(genre.id) { state.genre.added.append(genre.id) }
            }
            if fromMenu {
                state.genre.menuOpen = false
                state.genre.query = ""
            }
        case .genreQueryChanged(let query):
            state.genre.query = query
            state.genre.menuOpen = true
            state.genre.searching = true
            state.genre.showsLoading = false
            state.genre.searchFailed = false
        case .genreMenuChanged(let isOpen):
            state.genre.menuOpen = isOpen
            if !isOpen { state.genre.showsLoading = false }
        case .genreSearchLoading(let query):
            if query == state.genre.query, state.genre.searching { state.genre.showsLoading = true }
        case .genreSearchFinished(let query, let results):
            guard query == state.genre.query else { return }
            state.genre.searching = false
            state.genre.showsLoading = false
            state.genre.searchFailed = results == nil
            state.genre.results = results ?? []
        default:
            break
        }
    }

    private static func reduceImage(_ state: inout GeneralCreateState, _ event: GeneralCreateEvent) {
        switch event {
        case .imagePreparing(let slot):
            state.invalidImages.remove(slot)
            state.uploading.insert(slot)
        case .imagePrepared(let slot, let source):
            state.uploading.remove(slot)
            if let source, state.form.hasSlot(slot) {
                state.cropping = GeneralCropRequest(slot: slot, source: source)
            } else if source == nil {
                state.invalidImages.insert(slot)
            }
        case .cropCancelled:
            state.cropping = nil
        case .uploadStarted(let slot):
            state.cropping = nil
            state.invalidImages.remove(slot)
            state.uploading.insert(slot)
        case .uploadFinished(let slot, let image):
            state.uploading.remove(slot)
            if let image, state.form.hasSlot(slot) { state.form.setImage(image, at: slot) }
        case .imageRemoved(let slot):
            guard state.isEditable else { return }
            state.form.setImage(nil, at: slot)
            state.invalidImages.remove(slot)
        default:
            break
        }
    }
}

extension GeneralCreateState {
    /// 입력과 초점 기록으로 보이는 오류를 다시 셉니다. 첫 등록 시도 전에는 초점이 떠난 칸의 최소 길이와 이름 중복만 보입니다.
    func revalidated() -> GeneralCreateState {
        var state = self
        var visible: [GeneralFieldTarget: GeneralErrorReason] = [:]
        for error in validationErrors()
        where validated || (touched.contains(error.target) && error.reason.showsBeforeSubmit) {
            visible[error.target] = visible[error.target] ?? error.reason
        }
        if let reviewForm {
            state.reviewReasons = reviewReasons.keeping(unchangedFrom: reviewForm, in: form)
        }
        for (target, text) in state.reviewReasons.fields where visible[target] == nil {
            visible[target] = .review(text)
        }
        state.errors = visible
        return state
    }

    /// 등록을 막는 첫 오류입니다. 탭 순서, 탭 안에서는 칸 순서입니다. 검수 사유는 막지 않습니다.
    func firstError() -> GeneralFieldTarget? {
        validationErrors().min { $0.target.tab < $1.target.tab }?.target
    }

    /// 입력 검증 오류입니다. 수정은 보낼 필드의 오류만 보고 처음부터 있던 장르는 제공 장르가 아니어도 받습니다.
    private func validationErrors() -> [GeneralFieldError] {
        var allowed = genre.catalog.map { Set($0.genres.map(\.name)) }
        if let editBase { allowed?.formUnion(editBase.originalForm.genres) }
        let all = GeneralStoryValidation.errors(form, allowedGenres: allowed)
        return editBase?.filter(all, form: form) ?? all
    }
}
