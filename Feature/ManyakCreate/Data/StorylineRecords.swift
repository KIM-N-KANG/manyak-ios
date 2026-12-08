import Foundation
import ManyakCommon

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
            // 다른 결과로 낸 완성 요청은 같은 입력일 수 없어 버립니다.
            let completion = decode(StoryCompletionCommand.self, row.completionCommand)
                .flatMap { $0.simpleCreationId == generation.simpleCreationId ? $0 : nil }
            return .result(
                generation,
                command: command,
                progress: decode(CreationProgress.self, row.progress) ?? CreationProgress(),
                completion: completion,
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

    func saveResult(_ result: StorylineSessionResult, draftId: String, serverDraftVersion: Int64?) async -> Bool {
        await savePending(
            draftId: draftId,
            stage: .storyDraft,
            command: result.command,
            result: result,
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
        result: StorylineSessionResult?,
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
            completionCommand: encode(result?.completion),
            generation: encode(result?.generation),
            progress: encode(result?.progress),
            keywordSnapshot: nil,
            createdAt: firstSavedAt(draftId: draftId, ownerId: ownerId),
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
