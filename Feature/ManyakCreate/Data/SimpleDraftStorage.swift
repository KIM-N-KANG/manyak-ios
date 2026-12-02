import Foundation
import ManyakCommon

extension CreationProgressRepository: SimpleDraftStorage {
    func openDraft(draftId: String, from resume: SimpleDraftResume) async -> SimpleDraftOpening {
        guard let ownerId = currentOwnerId() else { return .failed }
        switch resume {
        case .server:
            // 이 세션의 진행 기록이 다른 곳에서 갈라진 같은 ID의 기기 기록을 덮지 않게 먼저 떼어 둡니다.
            do {
                let newDraftId = UUID().uuidString.lowercased()
                if try await records.detachPendingCreation(draftId: draftId, ownerId: ownerId, newDraftId: newDraftId) {
                    publish(.recordsChanged)
                }
            } catch {
                return .failed
            }
        case .device:
            let row: PendingStoryCreationRecord?
            do {
                row = try await records.pendingCreation(draftId: draftId, ownerId: ownerId)
            } catch {
                return .failed
            }
            if let row, let opening = await deviceOpening(row) { return opening }
        }
        return await openServerDraft(draftId: draftId, ownerId: ownerId)
    }

    func saveKeywords(
        _ snapshot: KeywordDraftSnapshot,
        draftId: String,
        serverDraftVersion: Int64?
    ) async -> DraftSaveResult {
        guard let ownerId = currentOwnerId() else { return .failed(.general) }
        guard let version = serverDraftVersion else {
            return await saveDeviceKeywords(snapshot, draftId: draftId, ownerId: ownerId)
        }
        // 입력을 모두 지운 저장은 서버 초안을 지웁니다.
        guard snapshot.hasInput else {
            guard version > 0 else { return .saved(serverDraftVersion: 0) }
            guard await deleteServerDraft(draftId, ownerId: ownerId) else { return .failed(.general) }
            publish(.recordsChanged)
            return .saved(serverDraftVersion: 0)
        }
        return await put(draftId: draftId, body: .keyword(snapshot, baseVersion: version == 0 ? nil : version))
    }

    func saveStorylines(
        _ result: StorylineSessionResult,
        draftId: String,
        serverDraftVersion: Int64?
    ) async -> DraftSaveResult {
        guard let version = serverDraftVersion else {
            let saved = await saveResult(
                draftId: draftId,
                generation: result.generation,
                command: result.command,
                progress: result.progress,
                serverDraftVersion: nil
            )
            return saved ? .saved(serverDraftVersion: nil) : .failed(.general)
        }
        guard let ownerId = currentOwnerId() else { return .failed(.general) }
        let payload = StoryDraftPayload(
            generation: result.generation,
            command: result.command,
            progress: result.progress
        )
        let saved = await put(
            draftId: draftId,
            body: .story(payload, generation: result.generation, baseVersion: version == 0 ? nil : version)
        )
        if case .saved = saved {
            // 같은 제작이 서버 초안 한 장으로만 보이게 기기 기록을 지웁니다. 지우지 못하면 다음 저장에서 다시 지웁니다.
            if (try? await records.deletePendingCreation(draftId: draftId, ownerId: ownerId)) != nil {
                publish(.recordsChanged)
            }
        }
        return saved
    }

    // MARK: 열기

    /// 기기 기록을 정본으로 엽니다. 해석하지 못한 행은 없는 것으로 보고 서버 초안을 읽습니다.
    private func deviceOpening(_ row: PendingStoryCreationRecord) async -> SimpleDraftOpening? {
        switch row.stage {
        case .keywordDraft:
            guard
                let json = row.keywordSnapshot,
                let snapshot = try? JSONDecoder().decode(KeywordDraftSnapshot.self, from: Data(json.utf8))
            else { return nil }
            return .keyword(snapshot, serverDraftVersion: row.serverDraftVersion)
        case .storylineGeneration, .storyDraft:
            return await storylineRecord(draftId: row.draftId).map(SimpleDraftOpening.storyline)
        }
    }

    private func openServerDraft(draftId: String, ownerId: String) async -> SimpleDraftOpening {
        let response = try? await serverDrafts.draft(id: draftId)
        guard currentOwnerId() == ownerId else { return .failed }
        switch response {
        case .success(let detail):
            switch detail.content {
            case .keyword(let snapshot):
                return .keyword(snapshot, serverDraftVersion: detail.version)
            case .story(let payload, let generation?):
                return .storyline(
                    .result(
                        generation,
                        command: payload.generationRequest,
                        progress: payload.progress(in: generation),
                        serverDraftVersion: detail.version
                    )
                )
            case .story(_, generation: nil):
                // 결과를 잃은 초안은 같은 ID의 키워드 단계로 새로 시작하고, 남은 서버 초안은 다음 저장이 덮습니다.
                return .notFound(serverDraftVersion: detail.version)
            case .unreadable:
                return .failed
            }
        case .failure(.server(status: 404, _, _)):
            return .notFound(serverDraftVersion: nil)
        case .failure, nil:
            return .failed
        }
    }

    // MARK: 저장

    private func saveDeviceKeywords(
        _ snapshot: KeywordDraftSnapshot,
        draftId: String,
        ownerId: String
    ) async -> DraftSaveResult {
        do {
            let row = try await records.pendingCreation(draftId: draftId, ownerId: ownerId)
            // 생성 중이나 결과 기록은 키워드 입력으로 덮지 않습니다.
            if let row, row.stage != .keywordDraft { return .failed(.general) }
            if snapshot.hasInput {
                guard let json = String(data: try JSONEncoder().encode(snapshot), encoding: .utf8) else {
                    return .failed(.general)
                }
                try await records.savePendingCreation(
                    PendingStoryCreationRecord(
                        draftId: draftId,
                        ownerId: ownerId,
                        stage: .keywordDraft,
                        keywordSnapshot: json,
                        createdAt: Int64(Date().timeIntervalSince1970 * 1000),
                        serverDraftVersion: nil
                    )
                )
            } else if row != nil {
                try await records.deletePendingCreation(draftId: draftId, ownerId: ownerId)
            }
        } catch {
            return .failed(.general)
        }
        publish(.recordsChanged)
        return .saved(serverDraftVersion: nil)
    }

    /// 서버 초안에 씁니다. 기준 version이 있는 저장이 거절됐는데 초안이 사라졌으면 같은 ID와 입력으로 새로 씁니다.
    private func put(draftId: String, body: SimpleDraftSaveBody) async -> DraftSaveResult {
        switch try? await serverDrafts.saveDraft(id: draftId, body: body) {
        case .success(let version):
            return .saved(serverDraftVersion: version)
        case .failure(.server(_, "DRAFT_VERSION_CONFLICT", _)):
            // 오류 응답의 세부 항목은 공용 오류에 실리지 않아 지금 version을 상세로 확인합니다.
            guard case .success(let detail) = try? await serverDrafts.draft(id: draftId) else {
                return .failed(.general)
            }
            return .conflict(version: detail.version)
        case .failure(.server(_, "DRAFT_LIMIT_EXCEEDED", _)):
            return .failed(.limitExceeded)
        case .failure(.server(_, "DRAFT_PAYLOAD_TOO_LARGE", _)):
            return .failed(.tooLarge)
        case .failure(.server) where body.baseVersion != nil:
            guard case .failure(.server(status: 404, _, _)) = try? await serverDrafts.draft(id: draftId) else {
                return .failed(.general)
            }
            return await put(draftId: draftId, body: body.withoutBaseVersion())
        case .failure, nil:
            return .failed(.general)
        }
    }
}
