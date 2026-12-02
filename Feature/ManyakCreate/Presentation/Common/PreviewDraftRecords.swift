#if DEBUG
    import Foundation

    /// 확인 화면의 기기 기록과 초안 저장입니다. 실제 기록과 서버에 쓰지 않습니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 실행 인자 `-draftSave`로 임시 저장의 결과를 고릅니다. `saved`(기본), `saving`(끝나지 않음), `conflict`, `failed`.
    @MainActor
    final class PreviewDraftRecords: SimpleDraftRecords {
        var record: StorylineRecord?
        /// 카드로 열었을 때 읽은 초안입니다. 없으면 `record`를 씁니다.
        var opening: SimpleDraftOpening?

        func storylineRecord(draftId: String) async -> StorylineRecord? { record }

        func saveGenerating(
            draftId: String,
            command: StorylineGenerationCommand,
            serverDraftVersion: Int64?
        ) async -> Bool { true }

        func saveResult(
            draftId: String,
            generation: StorylineGeneration,
            command: StorylineGenerationCommand,
            progress: CreationProgress,
            serverDraftVersion: Int64?
        ) async -> Bool { true }

        func removeDraftRecord(draftId: String) async -> Bool { true }

        func openDraft(draftId: String, from resume: SimpleDraftResume) async -> SimpleDraftOpening {
            if let opening { return opening }
            return record.map(SimpleDraftOpening.storyline) ?? .notFound(serverDraftVersion: nil)
        }

        func saveKeywords(
            _ snapshot: KeywordDraftSnapshot,
            draftId: String,
            serverDraftVersion: Int64?
        ) async -> DraftSaveResult {
            await Self.saveResult()
        }

        func saveStorylines(
            _ result: StorylineSessionResult,
            draftId: String,
            serverDraftVersion: Int64?
        ) async -> DraftSaveResult {
            await Self.saveResult()
        }

        private static func saveResult() async -> DraftSaveResult {
            try? await Task.sleep(for: .milliseconds(300))
            switch UserDefaults.standard.string(forKey: "draftSave") {
            case "saving":
                try? await Task.sleep(for: .seconds(3600))
                return .failed(.general)
            case "conflict": return .conflict(version: 2)
            case "failed": return .failed(.general)
            default: return .saved(serverDraftVersion: 1)
            }
        }
    }
#endif
