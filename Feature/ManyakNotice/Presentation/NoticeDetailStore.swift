import ManyakCommon
import Observation

public enum NoticeDetailIntent: Sendable {
    case appeared
    case retry
}

public enum NoticeDetailEvent: Sendable {
    case loadChanged(NoticeDetailLoad)
}

public enum NoticeDetailLoad: Equatable, Sendable {
    case loading
    /// 미게시와 삭제는 404입니다. 다시 시도 없이 목록으로 가는 버튼만 둡니다.
    case notFound
    case failed
    case loaded(NoticeDetail)
}

public struct NoticeDetailState: Equatable, Sendable {
    var load = NoticeDetailLoad.loading
}

/// 공지 상세의 Store입니다. 상세를 성공적으로 받았을 때만 기기 읽음을 기록합니다.
@MainActor
public final class NoticeDetailStore: MviStore<NoticeDetailIntent, NoticeDetailEvent, NoticeDetailState, Never> {
    private enum Work: Hashable {
        case load
    }

    private let noticeId: String
    private let api: any NoticeReading
    private let record: NoticeReadRecord
    private var hasAppeared = false

    public convenience init(noticeId: String, api: NoticeAPI, record: NoticeReadRecord) {
        self.init(noticeId: noticeId, reading: api, record: record)
    }

    init(noticeId: String, reading api: any NoticeReading, record: NoticeReadRecord) {
        self.noticeId = noticeId
        self.api = api
        self.record = record
        super.init(initialState: NoticeDetailState())
    }

    public override func handle(_ intent: NoticeDetailIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            load()
        case .retry:
            if !isRunning(Work.load) { load() }
        }
    }

    public override nonisolated static func reduce(
        _ state: NoticeDetailState,
        _ event: NoticeDetailEvent
    ) -> NoticeDetailState {
        switch event {
        case .loadChanged(let load):
            NoticeDetailState(load: load)
        }
    }

    private func load() {
        let api = api
        let noticeId = noticeId
        let record = record
        dispatch(.loadChanged(.loading))
        launch(Work.load, policy: .singleFlight) { output throws(CancellationError) in
            switch try await api.detail(id: noticeId) {
            case .success(let detail):
                await record.markRead(detail.id)
                await output.send(.loadChanged(.loaded(detail)))
            case .failure(.server(status: 404, _, _)):
                await output.send(.loadChanged(.notFound))
            case .failure:
                await output.send(.loadChanged(.failed))
            }
        }
    }
}
