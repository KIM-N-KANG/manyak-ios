import Foundation
import ManyakCommon

/// 일반 제작 화면이 쓰는 회원 기록입니다. 접수한 초안 ID를 남겨 그 ID의 늦은 저장과 재사용을 막습니다.
@MainActor
protocol GeneralCreationRecords: AnyObject, Sendable {
    /// 지금 회원 ID입니다. 요청 사이에 바뀌었으면 늦은 결과를 반영하지 않습니다.
    var memberId: String? { get }
    /// 접수한 초안이면 `true`, 읽지 못했으면 `nil`입니다.
    func isGeneralDraftAccepted(_ draftId: String) async -> Bool?
    /// 접수를 남기고 제작 탭에 제출 변화를 알립니다. 남기지 못하면 `false`입니다.
    func recordGeneralAcceptance(draftId: String, submissionId: String, ownerId: String) async -> Bool
    /// 재제출과 수정이 접수되거나 반영됐습니다. 제작 탭이 제출본 목록을 다시 읽습니다.
    func notifySubmissionChanged()
}

extension CreationProgressRepository: GeneralCreationRecords {
    var memberId: String? { currentOwnerId() }

    func isGeneralDraftAccepted(_ draftId: String) async -> Bool? {
        guard let ownerId = currentOwnerId() else { return nil }
        guard let rows = try? await records.acceptedGeneralDrafts(ownerId: ownerId) else { return nil }
        return rows.contains { $0.draftId == draftId }
    }

    func recordGeneralAcceptance(draftId: String, submissionId: String, ownerId: String) async -> Bool {
        do {
            try await records.recordAcceptedGeneralDraft(
                GeneralStoryDraftRecord(ownerId: ownerId, draftId: draftId, acceptedSubmissionId: submissionId)
            )
        } catch {
            return false
        }
        publish(.submissionChanged)
        publish(.recordsChanged)
        return true
    }

    func notifySubmissionChanged() {
        publish(.submissionChanged)
    }

    /// 접수한 일반 제작 초안 ID입니다. 서버가 아직 지우지 않은 그 초안 카드를 제작 탭에서 뺍니다.
    func acceptedGeneralDraftIds(ownerId: String) async -> Set<String> {
        Set(((try? await records.acceptedGeneralDrafts(ownerId: ownerId)) ?? []).map(\.draftId))
    }
}
