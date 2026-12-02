import Foundation
import Synchronization

@testable import ManyakCommon
@testable import ManyakCreate

final class FakeGeneralDrafts: GeneralDraftRequests {
    private struct State {
        var detail: DomainResult<GeneralDraftDetail> = .failure(.network)
        var detailCount = 0
        var saveResults: [DomainResult<Int64>] = []
        var savedBodies: [GeneralDraftSaveBody] = []
    }

    private let state = Mutex(State())
    /// 저장 응답을 붙잡아 둡니다.
    let gate = FakeGate()
    var detail: DomainResult<GeneralDraftDetail> {
        get { state.withLock { $0.detail } }
        set { state.withLock { $0.detail = newValue } }
    }
    var saveResults: [DomainResult<Int64>] {
        get { state.withLock { $0.saveResults } }
        set { state.withLock { $0.saveResults = newValue } }
    }
    var detailCount: Int { state.withLock { $0.detailCount } }
    var savedBodies: [GeneralDraftSaveBody] { state.withLock { $0.savedBodies } }

    func generalDraft(id: String) async throws(CancellationError) -> DomainResult<GeneralDraftDetail> {
        state.withLock { state in
            state.detailCount += 1
            return state.detail
        }
    }

    func saveGeneralDraft(id: String, body: GeneralDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64>
    {
        state.withLock { $0.savedBodies.append(body) }
        await gate.pass()
        return state.withLock { state in
            state.saveResults.isEmpty ? .success(Int64(state.savedBodies.count) + 10) : state.saveResults.removeFirst()
        }
    }
}

final class FakeGeneralStories: GeneralStoryRequests {
    private struct State {
        var presignResult: DomainResult<ImagePresign> = .success(
            ImagePresign(uploadUrl: "https://upload.example.com/put", objectKey: "uploaded")
        )
        var registerResult: DomainResult<String> = .success("s1")
        var uploads = 0
        var registered: [GeneralStoryRequest] = []
        var presignStoryIds: [String?] = []
        var submissionResults: [DomainResult<GeneralSubmission>] = []
        var submissionFallback: DomainResult<GeneralSubmission> = .failure(.network)
        var submissionCalls = 0
        var resubmitResult: DomainResult<String>?
        var resubmitted: [(id: String, request: GeneralStoryRequest)] = []
        var editFormResults: [DomainResult<GeneralEditForm>] = []
        var editFormCalls = 0
        var updateResult: DomainResult<GeneralUpdateResult> = .success(.updated)
        var patches: [GeneralStoryPatch] = []
        var deleteCoverResult: DomainResult<Void> = .success(())
        var calls: [String] = []
    }

    private let state = Mutex(State())
    /// 등록 응답을 붙잡아 둡니다.
    let gate = FakeGate()
    var presignResult: DomainResult<ImagePresign> {
        get { state.withLock { $0.presignResult } }
        set { state.withLock { $0.presignResult = newValue } }
    }
    var registerResult: DomainResult<String> {
        get { state.withLock { $0.registerResult } }
        set { state.withLock { $0.registerResult = newValue } }
    }
    /// 차례로 돌려줄 제출본 상세입니다. 다 쓰면 `submissionFallback`입니다.
    var submissionResults: [DomainResult<GeneralSubmission>] {
        get { state.withLock { $0.submissionResults } }
        set { state.withLock { $0.submissionResults = newValue } }
    }
    var submissionFallback: DomainResult<GeneralSubmission> {
        get { state.withLock { $0.submissionFallback } }
        set { state.withLock { $0.submissionFallback = newValue } }
    }
    /// 없으면 보낸 제출본 ID로 접수합니다.
    var resubmitResult: DomainResult<String>? {
        get { state.withLock { $0.resubmitResult } }
        set { state.withLock { $0.resubmitResult = newValue } }
    }
    /// 차례로 돌려줄 수정 폼입니다. 마지막 값은 계속 돌려줍니다.
    var editFormResults: [DomainResult<GeneralEditForm>] {
        get { state.withLock { $0.editFormResults } }
        set { state.withLock { $0.editFormResults = newValue } }
    }
    var updateResult: DomainResult<GeneralUpdateResult> {
        get { state.withLock { $0.updateResult } }
        set { state.withLock { $0.updateResult = newValue } }
    }
    var deleteCoverResult: DomainResult<Void> {
        get { state.withLock { $0.deleteCoverResult } }
        set { state.withLock { $0.deleteCoverResult = newValue } }
    }
    var uploads: Int { state.withLock { $0.uploads } }
    var registered: [GeneralStoryRequest] { state.withLock { $0.registered } }
    var presignStoryIds: [String?] { state.withLock { $0.presignStoryIds } }
    var submissionCalls: Int { state.withLock { $0.submissionCalls } }
    var resubmitted: [(id: String, request: GeneralStoryRequest)] { state.withLock { $0.resubmitted } }
    var editFormCalls: Int { state.withLock { $0.editFormCalls } }
    var patches: [GeneralStoryPatch] { state.withLock { $0.patches } }
    /// 수정 요청 순서입니다.
    var calls: [String] { state.withLock { $0.calls } }

    func presign(
        kind: GeneralImageKind,
        contentLength: Int,
        storyId: String?
    ) async throws(CancellationError) -> DomainResult<ImagePresign> {
        state.withLock { state in
            state.presignStoryIds.append(storyId)
            return state.presignResult
        }
    }

    func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void> {
        state.withLock { $0.uploads += 1 }
        return .success(())
    }

    func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
        state.withLock { $0.registered.append(request) }
        await gate.pass()
        return registerResult
    }

    func submission(id: String) async throws(CancellationError) -> DomainResult<GeneralSubmission> {
        state.withLock { state in
            state.submissionCalls += 1
            return state.submissionResults.isEmpty ? state.submissionFallback : state.submissionResults.removeFirst()
        }
    }

    func resubmit(id: String, request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
        state.withLock { state in
            state.resubmitted.append((id, request))
            return state.resubmitResult ?? .success(id)
        }
    }

    func editForm(storyId: String) async throws(CancellationError) -> DomainResult<GeneralEditForm> {
        state.withLock { state in
            state.editFormCalls += 1
            guard let first = state.editFormResults.first else { return .failure(.network) }
            if state.editFormResults.count > 1 { state.editFormResults.removeFirst() }
            return first
        }
    }

    func update(
        storyId: String,
        patch: GeneralStoryPatch
    ) async throws(CancellationError) -> DomainResult<GeneralUpdateResult> {
        state.withLock { state in
            state.patches.append(patch)
            state.calls.append("update")
            return state.updateResult
        }
    }

    func deleteCover(storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        state.withLock { state in
            state.calls.append("deleteCover")
            return state.deleteCoverResult
        }
    }
}

/// 붙잡은 동안 지나가려는 호출을 세워 두는 문입니다.
final class FakeGate: Sendable {
    private struct State {
        var isHeld = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func hold() {
        state.withLock { $0.isHeld = true }
    }

    func release() {
        let waiters = state.withLock { state in
            state.isHeld = false
            defer { state.waiters = [] }
            return state.waiters
        }
        for waiter in waiters { waiter.resume() }
    }

    func pass() async {
        await withCheckedContinuation { continuation in
            let waits = state.withLock { state in
                if state.isHeld { state.waiters.append(continuation) }
                return state.isHeld
            }
            if !waits { continuation.resume() }
        }
    }
}

@MainActor
final class FakeGeneralRecords: GeneralCreationRecords {
    var memberId: String? = "a"
    var acceptedValue: Bool? = false
    var recordResults: [Bool] = []
    private(set) var accepted: [String] = []
    private(set) var recordCalls = 0
    private(set) var acceptedChecks = 0
    private(set) var submissionChanges = 0

    func isGeneralDraftAccepted(_ draftId: String) async -> Bool? {
        acceptedChecks += 1
        return acceptedValue
    }

    func recordGeneralAcceptance(draftId: String, submissionId: String, ownerId: String) async -> Bool {
        recordCalls += 1
        let succeeded = recordResults.isEmpty ? true : recordResults.removeFirst()
        if succeeded { accepted.append(draftId) }
        return succeeded
    }

    func notifySubmissionChanged() {
        submissionChanges += 1
    }
}

final class FakeGeneralChats: ChatStarter {
    private let started = Mutex<[String]>([])
    var storyIds: [String] { started.withLock { $0 } }

    func startChat(
        storyId: String,
        startSettingId: String?,
        personaId: String?
    ) async throws(CancellationError) -> DomainResult<String> {
        started.withLock { $0.append(storyId) }
        return .success("c1")
    }
}
