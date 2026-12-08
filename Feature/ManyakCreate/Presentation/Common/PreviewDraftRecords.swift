#if DEBUG
    import Foundation
    import ManyakCommon

    /// 확인 화면의 첫 진입 안내 기록입니다. 기기 기록을 읽거나 쓰지 않고 실행 인자로 시작 상태만 정합니다.
    ///
    /// `-createTutorialStage`로 마친 단계를 고릅니다. `none`은 아무 단계도 마치지 않은 처음이고, 나머지는 기록 값
    /// (`intro`, `keyword`, `storyline`, `additional-info`)입니다. 인자가 없으면 안내를 열지 않습니다.
    struct PreviewTutorialProgress: CreateTutorialProgress {
        let finished: String?

        static func fromArguments() -> PreviewTutorialProgress? {
            guard let value = UserDefaults.standard.string(forKey: "createTutorialStage") else { return nil }
            return PreviewTutorialProgress(finished: value == "none" ? nil : value)
        }

        func recordFinished(_ value: String) {}
    }

    /// 확인 화면의 기기 기록과 초안 저장입니다. 실제 기록과 서버에 쓰지 않습니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 실행 인자 `-draftSave`로 임시 저장의 결과를 고릅니다. `saved`(기본), `saving`(끝나지 않음), `conflict`, `failed`.
    @MainActor
    final class PreviewDraftRecords: AdditionalInfoRecords {
        var record: StorylineRecord?
        /// 카드로 열었을 때 읽은 초안입니다. 없으면 `record`를 씁니다.
        var opening: SimpleDraftOpening?
        /// 완성 요청을 남기는 중에 머뭅니다. 아니면 남기지 못한 것으로 끝납니다.
        var holdsSubmission = false

        func storylineRecord(draftId: String) async -> StorylineRecord? { record }

        func saveGenerating(
            draftId: String,
            command: StorylineGenerationCommand,
            serverDraftVersion: Int64?
        ) async -> Bool { true }

        func saveResult(_ result: StorylineSessionResult, draftId: String, serverDraftVersion: Int64?) async -> Bool {
            true
        }

        /// 실제 완성 요청을 남기거나 보내지 않습니다.
        func submitCompletion(
            _ result: StorylineSessionResult,
            command: StoryCompletionCommand,
            serverDraftVersion: Int64?
        ) async -> Bool {
            try? await Task.sleep(for: holdsSubmission ? .seconds(3600) : .milliseconds(300))
            return false
        }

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
