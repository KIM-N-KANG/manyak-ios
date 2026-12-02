import Foundation
import ManyakCommon

/// 스토리라인 단계가 읽고 쓰는 기기 기록입니다. 해석하지 못한 행은 없는 것으로 봅니다.
enum StorylineRecord: Equatable, Sendable {
    /// 생성 요청을 보냈고 결과를 아직 받지 못했습니다.
    case generating(StorylineGenerationCommand, serverDraftVersion: Int64?)
    /// 생성 결과와 그 결과를 만든 요청입니다.
    case result(
        StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        serverDraftVersion: Int64?
    )
}

/// 스토리라인 단계의 기기 기록 통로입니다. 지금 회원이 없거나 쓰지 못하면 `false`입니다.
@MainActor
protocol StorylineRecords: AnyObject, Sendable {
    func storylineRecord(draftId: String) async -> StorylineRecord?
    func saveGenerating(
        draftId: String,
        command: StorylineGenerationCommand,
        serverDraftVersion: Int64?
    ) async -> Bool
    func saveResult(
        draftId: String,
        generation: StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        serverDraftVersion: Int64?
    ) async -> Bool
    func removeDraftRecord(draftId: String) async -> Bool
}

extension CreationProgressRepository: StorylineRecords {
    func storylineRecord(draftId: String) async -> StorylineRecord? {
        guard let ownerId = currentOwnerId() else { return nil }
        let row = try? await records.pendingCreation(draftId: draftId, ownerId: ownerId)
        guard currentOwnerId() == ownerId, let row else { return nil }
        let decoder = JSONDecoder()
        func decode<Value: Decodable>(_ type: Value.Type, _ json: String?) -> Value? {
            json.flatMap { try? decoder.decode(type, from: Data($0.utf8)) }
        }
        let command = decode(StorylineGenerationCommand.self, row.generationCommand)
        switch row.stage {
        case .keywordDraft:
            return nil
        case .storylineGeneration:
            return command.map { .generating($0, serverDraftVersion: row.serverDraftVersion) }
        case .storyDraft:
            guard let command, let generation = decode(StorylineGeneration.self, row.generation) else { return nil }
            return .result(
                generation,
                command: command,
                progress: decode(CreationProgress.self, row.progress) ?? CreationProgress(),
                serverDraftVersion: row.serverDraftVersion
            )
        }
    }

    func saveGenerating(
        draftId: String,
        command: StorylineGenerationCommand,
        serverDraftVersion: Int64?
    ) async -> Bool {
        await savePending(
            draftId: draftId,
            stage: .storylineGeneration,
            command: command,
            result: nil,
            serverDraftVersion: serverDraftVersion
        )
    }

    func saveResult(
        draftId: String,
        generation: StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        serverDraftVersion: Int64?
    ) async -> Bool {
        await savePending(
            draftId: draftId,
            stage: .storyDraft,
            command: command,
            result: (generation, progress),
            serverDraftVersion: serverDraftVersion
        )
    }

    func removeDraftRecord(draftId: String) async -> Bool {
        guard let ownerId = currentOwnerId() else { return false }
        do {
            try await records.deletePendingCreation(draftId: draftId, ownerId: ownerId)
        } catch {
            return false
        }
        publish(.recordsChanged)
        return true
    }

    /// 같은 초안의 행을 통째로 덮습니다. 처음 만든 시각은 저장소가 지킵니다.
    private func savePending(
        draftId: String,
        stage: PendingCreationStage,
        command: StorylineGenerationCommand,
        result: (generation: StorylineGeneration, progress: CreationProgress)?,
        serverDraftVersion: Int64?
    ) async -> Bool {
        guard let ownerId = currentOwnerId() else { return false }
        let encoder = JSONEncoder()
        func encode(_ value: (some Encodable)?) -> String? {
            value.flatMap { try? encoder.encode($0) }.flatMap { String(data: $0, encoding: .utf8) }
        }
        let record = PendingStoryCreationRecord(
            draftId: draftId,
            ownerId: ownerId,
            stage: stage,
            generationCommand: encode(command),
            completionCommand: nil,
            generation: encode(result?.generation),
            progress: encode(result?.progress),
            keywordSnapshot: nil,
            createdAt: Int64(Date().timeIntervalSince1970 * 1000),
            serverDraftVersion: serverDraftVersion
        )
        do {
            try await records.savePendingCreation(record)
        } catch {
            return false
        }
        publish(.recordsChanged)
        return true
    }
}
