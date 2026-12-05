import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork

/// 제작 탭에 기기 진행 카드와 완성 요청을 주는 `CreationProgressAccess` 구현입니다. 앱에 하나만 둡니다.
///
/// 서버 초안 목록은 마지막 성공 목록을 회원 ID와 함께 메모리에 둡니다. 같은 회원의 다시 읽기가 실패하면 그 목록을 쓰고,
/// 다른 회원의 목록은 버립니다.
@MainActor
public final class CreationProgressRepository: CreationProgressAccess, UserScopedStore, CompletionSubmission {
    public nonisolated let storeName = "creation-progress"

    let records: CreationRecordStore
    let serverDrafts: any ServerDraftList
    let currentOwnerId: @MainActor () -> String?
    private var serverCache: (ownerId: String, cards: [ServerDraftCard])?
    private var subscribers: [UUID: AsyncStream<CreationProgressChange>.Continuation] = [:]
    private let completionRequests: any StoryCompletionRequests
    private let trials: any TrialsAccess
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private lazy var completions = StoryCompletionExecutor(
        records: records,
        requests: completionRequests,
        trials: trials,
        analytics: analytics,
        currentOwnerId: currentOwnerId,
        clock: clock,
        publish: { [weak self] in self?.publish($0) }
    )

    /// `currentOwnerId`는 지금 회원의 ID입니다. 프로필을 아직 받지 못했으면 `nil`입니다.
    /// `trials`는 완성을 확정한 뒤 다시 읽습니다.
    public convenience init(
        records: CreationRecordStore,
        client: AuthorizedHTTPClient,
        trials: any TrialsAccess,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        currentOwnerId: @escaping @MainActor () -> String?
    ) {
        self.init(
            records: records,
            serverDrafts: StoryDraftAPI(client: client),
            completionRequests: StoryCompletionAPI(client: client),
            trials: trials,
            analytics: analytics,
            clock: clock,
            currentOwnerId: currentOwnerId
        )
    }

    init(
        records: CreationRecordStore,
        serverDrafts: any ServerDraftList,
        completionRequests: any StoryCompletionRequests,
        trials: any TrialsAccess,
        analytics: any AnalyticsTracking,
        clock: any AppClock = SystemClock(),
        currentOwnerId: @escaping @MainActor () -> String?
    ) {
        self.records = records
        self.serverDrafts = serverDrafts
        self.completionRequests = completionRequests
        self.trials = trials
        self.analytics = analytics
        self.clock = clock
        self.currentOwnerId = currentOwnerId
    }

    public func drafts() async -> [CreationDraftSummary] {
        guard let ownerId = currentOwnerId() else { return [] }
        let pending = (try? await records.pendingCreations(ownerId: ownerId)) ?? []
        let requests = (try? await records.completionRequests(ownerId: ownerId)) ?? []
        let accepted = await acceptedGeneralDraftIds(ownerId: ownerId)
        // 기다리는 동안 회원이 바뀌었으면 이전 회원의 카드를 내지 않습니다.
        guard currentOwnerId() == ownerId else { return [] }
        let server = (serverCache?.ownerId == ownerId ? serverCache?.cards ?? [] : [])
            .filter { !accepted.contains($0.draftId) }
        return CreationDraftMerge.drafts(pending: pending, requests: requests, server: server)
    }

    @discardableResult
    public func refreshDrafts() async -> Bool {
        guard let ownerId = currentOwnerId() else { return false }
        let result: DomainResult<[ServerDraftCard]>
        do {
            result = try await serverDrafts.draftCards()
        } catch {
            return false
        }
        guard currentOwnerId() == ownerId else { return false }
        switch result {
        case .success(let cards):
            serverCache = (ownerId, cards)
            return true
        case .failure:
            if serverCache?.ownerId != ownerId { serverCache = nil }
            return false
        }
    }

    public func completionRequests() async -> [CompletionRequestSummary] {
        guard let ownerId = currentOwnerId() else { return [] }
        let rows = (try? await records.completionRequests(ownerId: ownerId)) ?? []
        guard currentOwnerId() == ownerId else { return [] }
        return rows.map(CreationDraftMerge.summary)
    }

    /// 진행 중인 완성 요청마다 서버 결과를 확인합니다. 서버가 받지 못한 요청은 같은 요청으로 다시 보냅니다.
    /// 회원 ID가 없으면 아무것도 하지 않습니다.
    public func refreshCompletionRequests() async {
        await completions.refresh()
    }

    /// 실행자에서 도는 완성 요청 수입니다. 테스트가 전송과 확인이 끝났는지 볼 때 씁니다.
    var runningCompletionCount: Int { completions.runningCount }

    public func discard(draftId: String, onServer: Bool) async -> Bool {
        guard let ownerId = currentOwnerId() else { return false }
        let cachedCard = serverCache?.ownerId == ownerId ? serverCache?.cards.first { $0.draftId == draftId } : nil
        let removed: Bool
        if onServer {
            removed = await deleteServerDraft(draftId, ownerId: ownerId)
        } else {
            // 기기 기록이 가린 같은 초안의 서버 카드가 있으면 서버를 먼저 지워야 기록을 지운 뒤 서버 카드가 다시 보이지 않습니다.
            let row = try? await records.pendingCreation(draftId: draftId, ownerId: ownerId)
            if let base = row?.serverDraftVersion, let cachedCard, cachedCard.version <= base {
                guard await deleteServerDraft(draftId, ownerId: ownerId) else { return false }
            }
            do {
                try await records.deletePendingCreation(draftId: draftId, ownerId: ownerId)
                removed = true
            } catch {
                removed = false
            }
        }
        if removed { publish(.recordsChanged) }
        return removed
    }

    public func deleteCompletionRequest(requestId: String) async -> Bool {
        guard let ownerId = currentOwnerId() else { return false }
        do {
            try await records.deleteCompletionRequest(requestId: requestId, ownerId: ownerId)
        } catch {
            return false
        }
        publish(.recordsChanged)
        return true
    }

    /// 앱이 회원 프로필 도착과 변경에서 부릅니다.
    public func memberChanged() {
        if let ownerId = currentOwnerId(), serverCache?.ownerId != ownerId { serverCache = nil }
        publish(.memberChanged)
    }

    /// 로그아웃 정리에서 이전 회원의 서버 초안 목록을 메모리에서 비웁니다. 제작 데이터베이스 행은 남깁니다.
    public nonisolated func clearUserData() async -> Bool {
        await clearServerCache()
        return true
    }

    private func clearServerCache() {
        serverCache = nil
    }

    public func changes() -> AsyncStream<CreationProgressChange> {
        let (stream, continuation) = AsyncStream.makeStream(of: CreationProgressChange.self)
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[id] = nil }
        }
        return stream
    }

    /// 제작 화면과 완성 실행자가 기록을 바꾼 뒤 제작 탭에 알립니다.
    func publish(_ change: CreationProgressChange) {
        for continuation in subscribers.values { continuation.yield(change) }
    }

    /// 새로 쓰는 기기 행의 처음 저장한 시각입니다. 서버 초안을 이어 가는 행은 그 초안의 시각을 이어 제작 탭 순서가 그대로입니다.
    func firstSavedAt(draftId: String, ownerId: String) -> Int64 {
        let server =
            serverCache?.ownerId == ownerId
            ? serverCache?.cards.first { $0.draftId == draftId }?.createdAt : nil
        return Int64((server ?? clock.now()).timeIntervalSince1970 * 1000)
    }

    /// 완성 요청 행을 저장하고 그 초안의 편집 행을 같은 트랜잭션에서 지운 뒤 보냅니다. 저장하지 못하면 보내지 않고 `false`입니다.
    /// 처음 저장한 시각은 편집 행이 있으면 그 행의 것을, 없으면 이어 가는 서버 초안의 것을 씁니다.
    func submitCompletion(
        _ result: StorylineSessionResult,
        command: StoryCompletionCommand,
        serverDraftVersion: Int64?
    ) async -> Bool {
        guard let ownerId = currentOwnerId(), let draftId = command.draftId else { return false }
        let encoder = JSONEncoder()
        func encode(_ value: some Encodable) -> String? {
            (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
        }
        guard
            let completion = encode(command),
            let generation = encode(result.generation),
            let progress = encode(result.progress)
        else { return false }
        let request = StoryCompletionRequestRecord(
            requestId: command.requestId,
            ownerId: ownerId,
            completionCommand: completion,
            generationCommand: encode(result.command),
            generation: generation,
            progress: progress,
            submittedAt: Int64(clock.now().timeIntervalSince1970 * 1000),
            status: .pending,
            createdAt: firstSavedAt(draftId: draftId, ownerId: ownerId),
            serverDraftVersion: serverDraftVersion
        )
        do {
            try await records.submitCompletion(request, removingDraftId: draftId)
        } catch {
            return false
        }
        publish(.recordsChanged)
        // 저장하는 사이 회원이 바뀌었으면 보내지 않습니다. 그 회원이 돌아오면 복구 조회가 서버에 없음을 보고 다시 보냅니다.
        if currentOwnerId() == ownerId { completions.send(command, ownerId: ownerId) }
        return true
    }

    func deleteServerDraft(_ draftId: String, ownerId: String) async -> Bool {
        guard case .success = try? await serverDrafts.deleteDraft(id: draftId) else { return false }
        if serverCache?.ownerId == ownerId {
            serverCache?.cards.removeAll { $0.draftId == draftId }
        }
        return true
    }
}

/// 기기 기록, 완성 요청과 서버 초안 목록을 제작 탭 카드로 합치는 순수 규칙입니다.
enum CreationDraftMerge {
    static func drafts(
        pending: [PendingStoryCreationRecord],
        requests: [StoryCompletionRequestRecord],
        server: [ServerDraftCard]
    ) -> [CreationDraftSummary] {
        let local = pending.map(card)
        // 기기 기록이나 완성 요청이 기록 당시의 서버 version 이하인 같은 초안 카드를 가립니다. 더 큰 version은 다른 곳에서
        // 다시 저장한 것이라 별도 카드로 보입니다.
        var links: [String: Int64] = [:]
        for row in pending {
            if let version = row.serverDraftVersion { links[row.draftId] = max(links[row.draftId] ?? 0, version) }
        }
        for row in requests {
            if let version = row.serverDraftVersion, let draftId = CompletionCommandDraft.draftId(row.completionCommand)
            {
                links[draftId] = max(links[draftId] ?? 0, version)
            }
        }
        let visibleServer = server.filter { card in
            guard let base = links[card.draftId] else { return true }
            return card.version > base
        }
        let merged = local + visibleServer.map(card)
        // 처음 저장한 시각의 최근 순이고 시각이 없으면 뒤로 둡니다. 같은 시각은 합친 순서를 지킵니다.
        return merged.enumerated().sorted { lhs, rhs in
            switch (lhs.element.createdAt, rhs.element.createdAt) {
            case (let left?, let right?) where left != right: left > right
            case (.some, nil): true
            case (nil, .some): false
            default: lhs.offset < rhs.offset
            }
        }
        .map(\.element)
    }

    static func summary(_ row: StoryCompletionRequestRecord) -> CompletionRequestSummary {
        let status: CompletionRequestSummary.Status =
            if row.status == .completed, let storyId = row.storyId {
                .completed(storyId: storyId, title: row.storyTitle ?? "")
            } else {
                .completing
            }
        return CompletionRequestSummary(
            requestId: row.requestId,
            status: status,
            submittedAt: Date(timeIntervalSince1970: TimeInterval(row.submittedAt) / 1000),
            createdAt: row.createdAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
        )
    }

    private static func card(_ row: PendingStoryCreationRecord) -> CreationDraftSummary {
        let stage: CreationDraftSummary.Stage
        let resume: CreationDraftSummary.ResumePoint
        switch row.stage {
        case .keywordDraft:
            stage = .keyword
            resume = .keyword
        case .storylineGeneration:
            stage = .generatingStorylines
            resume = .storyline
        case .storyDraft:
            if let index = SelectedStoryline.index(row.progress) {
                stage = .additionalInfo
                resume = .additionalInfo(storylineIndex: index)
            } else {
                stage = .storyline
                resume = .storyline
            }
        }
        return CreationDraftSummary(
            draftId: row.draftId,
            stage: stage,
            resumePoint: resume,
            createdAt: row.createdAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) },
            onServer: false
        )
    }

    private static func card(_ server: ServerDraftCard) -> CreationDraftSummary {
        switch server.mode {
        case .simple(let keyword):
            CreationDraftSummary(
                draftId: server.draftId,
                stage: keyword ? .keyword : .storyline,
                resumePoint: keyword ? .keyword : .storyline,
                createdAt: server.createdAt,
                oneLineIntro: server.oneLineIntro,
                onServer: true
            )
        case .general:
            CreationDraftSummary(
                draftId: server.draftId,
                stage: .general,
                resumePoint: .general,
                createdAt: server.createdAt,
                title: server.title,
                oneLineIntro: server.oneLineIntro,
                thumbnailURL: server.thumbnailURL,
                onServer: true
            )
        }
    }
}

/// 편집 행 `progress` 열에서 고른 스토리라인 순번만 읽습니다. 나머지 키는 제작 화면이 해석합니다.
private enum SelectedStoryline {
    private struct Progress: Decodable {
        let selectedStorylineIndex: Int?
    }

    static func index(_ json: String?) -> Int? {
        guard let data = json?.data(using: .utf8) else { return nil }
        return (try? JSONDecoder().decode(Progress.self, from: data))?.selectedStorylineIndex
    }
}

/// 완성 요청 행 `completionCommand` 열에서 원 초안 ID만 읽습니다.
private enum CompletionCommandDraft {
    private struct Command: Decodable {
        let draftId: String?
    }

    static func draftId(_ json: String) -> String? {
        guard let data = json.data(using: .utf8) else { return nil }
        return (try? JSONDecoder().decode(Command.self, from: data))?.draftId
    }
}
