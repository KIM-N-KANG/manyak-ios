import Foundation
import ManyakCommon

/// 일반 제작 서버 초안 하나의 저장입니다. 화면 수명 동안 하나만 두고, 저장을 한 줄로 이어 앞 응답의 version을 다음 기준으로 씁니다.
@MainActor
final class GeneralDraftSaver {
    private let draftId: String
    private let requests: any GeneralDraftRequests
    /// 다음 저장의 기준 version입니다. `nil`은 서버에 아직 없는 초안입니다.
    private(set) var version: Int64?
    private var lastSaved: GeneralStoryForm?
    private var tail: Task<Void, Never>?
    /// 등록을 보낸 뒤로는 저장을 보내지 않습니다. 접수되면 서버가 초안을 지우므로 늦은 저장이 초안을 다시 만듭니다.
    private var isSuspended = false

    init(draftId: String, requests: any GeneralDraftRequests) {
        self.draftId = draftId
        self.requests = requests
    }

    /// 서버 초안을 열었으면 그 version과 내용을 기준으로 둡니다.
    func opened(_ form: GeneralStoryForm, version: Int64) {
        self.version = version
        lastSaved = form
    }

    /// 앞 저장이 끝난 뒤 보냅니다. `overwriting`은 충돌 확인에서 덮어쓰기로 고른 서버 version입니다.
    /// `isAllowed`는 보내기 직전에 확인합니다. 차례가 온 뒤에 확인해야 그 사이 시작한 등록과 엇갈리지 않습니다.
    func save(
        _ form: GeneralStoryForm,
        overwriting: Int64? = nil,
        isAllowed: @escaping @MainActor () async -> Bool = { true }
    ) async -> DraftSaveResult {
        let previous = tail
        let task = Task { [weak self] () -> DraftSaveResult in
            await previous?.value
            guard let self, !self.isSuspended, await isAllowed(), !self.isSuspended else { return .failed(.general) }
            return await self.put(form, overwriting: overwriting)
        }
        tail = Task { _ = await task.value }
        return await task.value
    }

    /// 새 저장을 막고 이미 보낸 저장이 끝나기를 기다립니다. 등록은 이것을 기다린 뒤 보냅니다.
    func suspend() async {
        isSuspended = true
        await tail?.value
    }

    /// 등록이 접수되지 않아 다시 고칠 수 있게 되면 저장을 다시 받습니다.
    func resume() {
        isSuspended = false
    }

    private func put(_ form: GeneralStoryForm, overwriting: Int64?) async -> DraftSaveResult {
        if overwriting == nil, let version, form == lastSaved { return .saved(serverDraftVersion: version) }
        let body = GeneralDraftSaveBody(form: form, baseVersion: overwriting ?? version)
        switch try? await requests.saveGeneralDraft(id: draftId, body: body) {
        case .success(let saved):
            version = saved
            lastSaved = form
            return .saved(serverDraftVersion: saved)
        case .failure(.server(_, "DRAFT_VERSION_CONFLICT", _)):
            // 오류 응답의 세부 항목은 공용 오류에 실리지 않아 지금 version을 상세로 확인합니다.
            guard case .success(let detail) = try? await requests.generalDraft(id: draftId) else {
                return .failed(.general)
            }
            return .conflict(version: detail.version)
        case .failure(.server(_, "DRAFT_LIMIT_EXCEEDED", _)):
            return .failed(.limitExceeded)
        case .failure(.server(_, "DRAFT_PAYLOAD_TOO_LARGE", _)):
            return .failed(.tooLarge)
        case .failure(.server) where body.baseVersion != nil:
            // 열어 둔 초안이 다른 곳에서 지워졌으면 입력을 잃지 않게 같은 ID로 새로 씁니다.
            guard case .failure(.server(status: 404, _, _)) = try? await requests.generalDraft(id: draftId) else {
                return .failed(.general)
            }
            version = nil
            return await put(form, overwriting: nil)
        case .failure, nil:
            return .failed(.general)
        }
    }
}
