import Foundation
import ManyakCommon
import Synchronization

@testable import ManyakNotice

final class FakeNoticeReading: NoticeReading {
    private struct State {
        var pages: [String?: DomainResult<NoticePage>] = [:]
        var details: [String: DomainResult<NoticeDetail>] = [:]
        var pageRequests: [String?] = []
    }

    private let state = Mutex(State())

    var pageRequests: [String?] {
        state.withLock { $0.pageRequests }
    }

    func setPage(after cursor: String?, _ result: DomainResult<NoticePage>) {
        state.withLock { $0.pages[cursor] = result }
    }

    func setDetail(_ id: String, _ result: DomainResult<NoticeDetail>) {
        state.withLock { $0.details[id] = result }
    }

    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<NoticePage> {
        state.withLock { state in
            state.pageRequests.append(cursor)
            return state.pages[cursor] ?? .failure(.network)
        }
    }

    func detail(id: String) async throws(CancellationError) -> DomainResult<NoticeDetail> {
        state.withLock { $0.details[id] ?? .failure(.network) }
    }
}

func notice(_ id: String, daysAgo: Double?, now: Date) -> NoticeSummary {
    NoticeSummary(
        id: id,
        title: "공지 \(id)",
        tag: .service,
        publishedAt: daysAgo.map { now.addingTimeInterval(-$0 * 24 * 60 * 60) }
    )
}

@MainActor
func makeReadRecord() -> NoticeReadRecord {
    NoticeReadRecord(defaults: UserDefaults(suiteName: "test.notice.\(UUID().uuidString)") ?? UserDefaults())
}
