import Foundation
import ManyakAnalytics
import ManyakCommon

/// 저장된 완성 요청 행을 서버로 보내고 결과를 행에 반영하는 앱 수명 실행자입니다. `CreationProgressRepository`가 하나 가집니다.
///
/// 같은 `requestId`의 전송과 복구 조회는 한 번에 하나만 돌고, 다른 요청끼리는 기다리지 않습니다. 결과는 시작할 때의
/// 회원이 아직 지금 회원일 때만 반영하고, 아니면 행을 진행 중으로 남겨 그 회원이 돌아왔을 때 다시 확인합니다.
/// 화면이 사라져도 반영을 끝내도록 화면의 작업이 아니라 이 객체의 작업에서 돕니다.
@MainActor
final class StoryCompletionExecutor {
    private let records: CreationRecordStore
    private let requests: any StoryCompletionRequests
    private let trials: any TrialsAccess
    private let analytics: any AnalyticsTracking
    private let currentOwnerId: @MainActor () -> String?
    private let publish: @MainActor (CreationProgressChange) -> Void
    private let clock: any AppClock
    /// 전송이나 복구 조회가 도는 요청입니다.
    private var running: Set<String> = []
    /// 이 실행에서 요청마다 보낸 시각과 멈춰서 다시 보낸 횟수입니다.
    private var resends: [String: StuckCompletionResend] = [:]

    init(
        records: CreationRecordStore,
        requests: any StoryCompletionRequests,
        trials: any TrialsAccess,
        analytics: any AnalyticsTracking,
        currentOwnerId: @escaping @MainActor () -> String?,
        clock: any AppClock,
        publish: @escaping @MainActor (CreationProgressChange) -> Void
    ) {
        self.records = records
        self.requests = requests
        self.trials = trials
        self.analytics = analytics
        self.currentOwnerId = currentOwnerId
        self.clock = clock
        self.publish = publish
    }

    /// 전송이나 복구 조회가 도는 요청 수입니다. 테스트가 실행자의 작업이 끝났는지 볼 때 씁니다.
    var runningCount: Int { running.count }

    /// 방금 저장한 요청을 보냅니다. 응답을 기다리지 않습니다.
    func send(_ command: StoryCompletionCommand, ownerId: String) {
        run(command.requestId) { executor in
            await executor.post(command, ownerId: ownerId)
        }
    }

    /// 지금 회원의 진행 중인 요청 가운데 전송이나 확인이 돌지 않는 요청마다 서버 결과를 확인하고 그 확인을 기다립니다.
    /// 다른 계기가 시작한 확인은 기다리지 않아, 오래 걸리는 재전송이 다른 회원이나 다른 요청의 확인을 막지 않습니다.
    func refresh() async {
        guard let ownerId = currentOwnerId() else { return }
        let rows = (try? await records.completionRequests(ownerId: ownerId)) ?? []
        guard currentOwnerId() == ownerId else { return }
        let checks = rows.filter { $0.status == .pending }.compactMap { row in
            run(row.requestId) { executor in
                await executor.check(row, ownerId: ownerId, notReceivedIsFailure: false)
            }
        }
        for check in checks { await check.value }
    }

    @discardableResult
    private func run(
        _ requestId: String,
        _ work: @escaping @MainActor (StoryCompletionExecutor) async -> Void
    ) -> Task<Void, Never>? {
        guard running.insert(requestId).inserted else { return nil }
        return Task {
            await work(self)
            running.remove(requestId)
        }
    }

    // MARK: 전송과 확인

    private func post(_ command: StoryCompletionCommand, ownerId: String) async {
        resends[command.requestId] = (resends[command.requestId] ?? StuckCompletionResend())
            .sent(at: clock.continuousNow())
        guard let response = try? await requests.complete(command), currentOwnerId() == ownerId else { return }
        switch response {
        case .success(let story):
            await complete(requestId: command.requestId, story: story, ownerId: ownerId)
        case .failure(.network), .failure(.unauthorized), .failure(.accountSuspended):
            // 서버가 받았을 수 있습니다. 다음 확인 계기에서 복구 조회로 판정합니다.
            break
        case .failure(let error) where error.isContentRejected:
            await demote(command.requestId, failure: .contentRejected, ownerId: ownerId)
        case .failure:
            // 이프 부족, 진행 중 충돌과 서버 오류는 서버가 기록한 결과로 판정합니다.
            guard let row = await row(command.requestId, ownerId: ownerId) else { return }
            await check(row, ownerId: ownerId, notReceivedIsFailure: true)
        }
    }

    /// 복구 조회입니다. `notReceivedIsFailure`는 방금 보낸 요청의 실패 응답 뒤라 서버에 없으면 실패로 볼지입니다.
    /// 다음 확인 계기에서 서버에 없으면 받지 못한 것이라 같은 요청을 다시 보냅니다. 진행 중이면 `StuckCompletionResend`를 따릅니다.
    private func check(_ row: StoryCompletionRequestRecord, ownerId: String, notReceivedIsFailure: Bool) async {
        guard let response = try? await requests.creationStatus(requestId: row.requestId), currentOwnerId() == ownerId
        else { return }
        switch response {
        case .success(.story(let id, let title)):
            await complete(requestId: row.requestId, story: CompletedStory(id: id, title: title), ownerId: ownerId)
        case .success(.failed), .success(.storylines):
            await demote(row.requestId, failure: .failed, ownerId: ownerId)
        case .failure(.server(status: 404, _, _)) where notReceivedIsFailure:
            await demote(row.requestId, failure: .failed, ownerId: ownerId)
        case .failure(.server(status: 404, _, _)):
            guard let command = Self.decode(StoryCompletionCommand.self, row.completionCommand) else { return }
            await post(command, ownerId: ownerId)
        case .success(.pending):
            await handleStuck(row, ownerId: ownerId)
        case .failure:
            break
        }
    }

    private func handleStuck(_ row: StoryCompletionRequestRecord, ownerId: String) async {
        let history = resends[row.requestId] ?? StuckCompletionResend()
        let submittedAt = Date(timeIntervalSince1970: TimeInterval(row.submittedAt) / 1000)
        switch history.decide(submittedAt: submittedAt, now: clock.now(), continuousNow: clock.continuousNow()) {
        case .wait:
            break
        case .resend:
            guard let command = Self.decode(StoryCompletionCommand.self, row.completionCommand) else { return }
            resends[row.requestId] = history.countingResend()
            await post(command, ownerId: ownerId)
        case .giveUp:
            await demote(row.requestId, failure: .failed, ownerId: ownerId)
        }
    }

    private func row(_ requestId: String, ownerId: String) async -> StoryCompletionRequestRecord? {
        (try? await records.completionRequests(ownerId: ownerId))?.first { $0.requestId == requestId }
    }

    // MARK: 반영

    /// 완성 스토리를 기록합니다. 이미 기록한 요청이면 분석을 다시 보내지 않습니다.
    private func complete(requestId: String, story: CompletedStory, ownerId: String) async {
        let marked =
            (try? await records.markCompleted(
                requestId: requestId,
                ownerId: ownerId,
                storyId: story.id,
                storyTitle: story.title
            )) ?? false
        resends[requestId] = nil
        guard marked, currentOwnerId() == ownerId else { return }
        analytics.track(.storyCreateCompleted(storyId: story.id))
        publish(.recordsChanged)
        // 이 완성이 무료 체험 한 회를 썼을 수 있어 다음 완성 비용이 낡은 값으로 보이지 않게 다시 읽습니다.
        try? await trials.refresh()
    }

    /// 확정 실패입니다. 요청을 지우고 같은 입력의 추가 정보 초안으로 되돌립니다. 쓰기가 실패하면 요청을 남겨 다음에 다시 판정합니다.
    /// 저장된 값을 읽지 못해 초안을 만들 수 없으면 요청만 지웁니다. 남기면 같은 판정을 끝없이 되풀이합니다.
    private func demote(_ requestId: String, failure: CompletionFailure, ownerId: String) async {
        guard let row = await row(requestId, ownerId: ownerId) else { return }
        let removed: Bool
        if let draft = Self.returnedDraft(from: row) {
            removed = (try? await records.demoteCompletion(requestId: requestId, restoring: draft)) == true
        } else {
            removed = (try? await records.deleteCompletionRequest(requestId: requestId, ownerId: ownerId)) != nil
        }
        guard removed else { return }
        resends[requestId] = nil
        guard currentOwnerId() == ownerId else { return }
        publish(.completionFailed(failure))
    }

    /// 완성 요청 행을 원 초안 ID의 추가 정보 초안으로 되돌린 행입니다. 원 명령, 화풍, 공개 범위, 서버 연결과 최초 시각을 잇습니다.
    /// 생성 결과나 명령을 읽지 못하면 `nil`입니다.
    static func returnedDraft(from row: StoryCompletionRequestRecord) -> PendingStoryCreationRecord? {
        guard
            let command = decode(StoryCompletionCommand.self, row.completionCommand),
            let generation = decode(StorylineGeneration.self, row.generation)
        else { return nil }
        var progress = decode(CreationProgress.self, row.progress) ?? CreationProgress()
        progress.selectedStorylineIndex =
            progress.selectedStorylineIndex ?? generation.storylines.firstIndex { $0.id == command.storylineId }
        progress.artStyle = command.artStyle ?? progress.artStyle
        progress.visibility =
            command.visibility == StoryCompletionCommand.privateVisibility
            ? StoryCompletionCommand.privateVisibility : nil
        return PendingStoryCreationRecord(
            draftId: command.draftId ?? UUID().uuidString.lowercased(),
            ownerId: row.ownerId,
            stage: .storyDraft,
            generationCommand: row.generationCommand,
            completionCommand: row.completionCommand,
            generation: row.generation,
            progress: (try? JSONEncoder().encode(progress)).flatMap { String(data: $0, encoding: .utf8) },
            createdAt: row.createdAt,
            serverDraftVersion: row.serverDraftVersion
        )
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, _ json: String) -> Value? {
        try? JSONDecoder().decode(type, from: Data(json.utf8))
    }
}
