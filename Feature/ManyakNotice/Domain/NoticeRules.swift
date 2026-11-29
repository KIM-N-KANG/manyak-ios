import Foundation
import ManyakCommon

/// 공개 공지 조회입니다. 인증 없이 읽습니다.
protocol NoticeReading: Sendable {
    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<NoticePage>
    func detail(id: String) async throws(CancellationError) -> DomainResult<NoticeDetail>
}

extension NoticeSummary {
    /// 새 공지로 보는 기간입니다. 경계인 30일째도 새 공지입니다.
    static let unreadWindow: TimeInterval = 30 * 24 * 60 * 60

    /// 게시 30일 안이며 기기의 최근 읽은 ID에 없으면 새 공지입니다. 미래 게시 시각도 새 공지입니다.
    func isUnread(readIds: Set<String>, now: Date) -> Bool {
        guard let publishedAt, !readIds.contains(id) else { return false }
        return now.timeIntervalSince(publishedAt) <= Self.unreadWindow
    }
}

extension NoticeDetail {
    /// 수정 시각이 게시보다 늦고 한국 날짜도 다를 때만 수정일을 보입니다.
    var shownUpdatedAt: Date? {
        guard let publishedAt, let updatedAt, updatedAt > publishedAt,
            SeoulDate.dayString(from: updatedAt) != SeoulDate.dayString(from: publishedAt)
        else { return nil }
        return updatedAt
    }
}

extension [NoticeSummary] {
    /// 다음 페이지를 이어 붙일 때 같은 공지가 두 번 보이지 않게 합니다.
    func appendingUnique(_ more: [NoticeSummary]) -> [NoticeSummary] {
        var seen = Set(map(\.id))
        return self + more.filter { seen.insert($0.id).inserted }
    }
}
