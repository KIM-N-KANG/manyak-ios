/// 이프 내역 목록이 그리는 상태입니다. 소비 화면 Store의 State가 이 값을 가지고 `reduced(_:)`로만 바꿉니다.
public struct CreditHistoryState: Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        /// 첫 페이지를 기다립니다. 목록 자리에 골격을 둡니다.
        case loading
        /// 첫 페이지를 받지 못했습니다. 목록 자리에서 다시 시도합니다.
        case failed
        case loaded(List)
    }

    /// 받은 목록입니다. 목록이 비었으면 빈 상태를 둡니다.
    public struct List: Equatable, Sendable {
        public fileprivate(set) var items: [CreditTransaction]
        public fileprivate(set) var nextCursor: CreditHistoryCursor?
        public fileprivate(set) var tail = Tail.idle
        /// 보던 목록 위에서 첫 페이지를 다시 읽는 중입니다. 응답까지 목록을 그대로 둡니다.
        public fileprivate(set) var isRefreshing = false

        fileprivate init(_ page: CreditTransactionPage) {
            items = page.items
            nextCursor = page.nextCursor
        }

        /// 목록 끝에 닿았을 때 다음 페이지를 이어 읽을지입니다. 실패한 뒤에는 재시도 버튼만 다시 읽습니다.
        public var loadsMoreAtEnd: Bool {
            nextCursor != nil && tail == .idle && !isRefreshing
        }
    }

    /// 목록 아래 다음 페이지 자리입니다.
    public enum Tail: Equatable, Sendable {
        case idle
        case loading
        /// 기존 목록은 그대로 두고 목록 아래에서 다시 시도합니다.
        case failed
    }

    public private(set) var content = Content.loading

    public init() {}

    /// 순수 함수입니다. 소비 화면 Store의 `reduce`에서 부릅니다.
    public func reduced(_ event: CreditHistoryEvent) -> CreditHistoryState {
        var next = self
        switch event {
        case .loadStarted:
            next.content = .loading
        case .loaded(let page):
            next.content = .loaded(List(page))
        case .loadFailed:
            next.content = .failed
        case .moreStarted:
            next.updateList { $0.tail = .loading }
        case .moreLoaded(let cursor, let page):
            // 결과가 반영되기 전에 같은 커서로 다시 읽었으면 같은 페이지를 두 번 붙이지 않습니다.
            next.updateList { list in
                guard list.nextCursor == cursor else { return }
                list.items += page.items
                list.nextCursor = page.nextCursor
                list.tail = .idle
            }
        case .moreFailed:
            next.updateList { $0.tail = .failed }
        case .refreshStarted:
            // 읽던 다음 페이지는 새 첫 페이지와 이어지지 않아 버립니다.
            next.updateList { list in
                list.isRefreshing = true
                if list.tail == .loading {
                    list.tail = .idle
                }
            }
        case .refreshFailed:
            next.updateList { $0.isRefreshing = false }
        case .cancelled:
            next.updateList { list in
                list.isRefreshing = false
                if list.tail == .loading {
                    list.tail = .idle
                }
            }
        }
        return next
    }

    private mutating func updateList(_ change: (inout List) -> Void) {
        guard case .loaded(var list) = content else { return }
        change(&list)
        content = .loaded(list)
    }
}

/// 내역 목록에서 올라오는 사용자 동작입니다. 소비 화면 Store의 Intent가 감싸 나릅니다.
public enum CreditHistoryIntent: Equatable, Sendable {
    /// 받은 목록이 없으면 첫 페이지를 읽습니다. 첫 조회 실패의 다시 시도도 이것입니다.
    case load
    /// 목록 끝에 닿았습니다. 다음 페이지 실패 뒤에는 읽지 않습니다.
    case reachEnd
    /// 목록 아래 다시 시도 버튼입니다.
    case retryMore
    /// 받아 둔 뒷 페이지를 버리고 커서 없이 첫 페이지를 다시 읽습니다.
    case refresh
    /// 내역을 떠납니다. 진행 중인 조회를 취소해 늦은 응답이 상태를 되살리지 않게 합니다.
    case leave
}

/// 내역 상태 전이의 입력입니다. 소비 화면 Store의 Event가 감싸 나릅니다.
public enum CreditHistoryEvent: Equatable, Sendable {
    case loadStarted
    case loaded(CreditTransactionPage)
    case loadFailed
    case moreStarted
    case moreLoaded(after: CreditHistoryCursor, CreditTransactionPage)
    case moreFailed
    case refreshStarted
    case refreshFailed
    case cancelled
}

/// 이프 내역의 조회 절차입니다. 충전 화면의 내역 탭과 채팅 메뉴의 이프 내역이 이 타입을 씁니다.
///
/// 내역 상태의 정본은 소비 화면 Store의 State라 이 타입은 상태를 들지 않습니다.
/// 첫 조회, 다음 페이지와 다시 읽기는 작업 키 하나를 같이 써서 겹치지 않습니다.
@MainActor
public struct CreditHistoryController {
    private let reader: any CreditTransactionReader

    public init(reader: any CreditTransactionReader) {
        self.reader = reader
    }

    /// 소비 화면 Store의 `handle(_:)`에서 부릅니다.
    ///
    /// - Parameter refreshFailed: 다시 읽기 실패 안내를 Store의 Effect로 만듭니다. 보던 목록은 그대로 둡니다.
    public func handle<Intent: Sendable, Event: Sendable, State, Effect: Sendable>(
        _ intent: CreditHistoryIntent,
        state: CreditHistoryState,
        store: MviStore<Intent, Event, State, Effect>,
        event: @escaping @Sendable (CreditHistoryEvent) -> Event,
        refreshFailed: Effect
    ) {
        switch intent {
        case .load:
            if case .loaded = state.content { return }
            read(nil, policy: .singleFlight, store: store) { result in
                switch result {
                case .success(let page): event(.loaded(page))
                case .failure: event(.loadFailed)
                }
            } started: {
                event(.loadStarted)
            }
        case .reachEnd, .retryMore:
            guard case .loaded(let list) = state.content, let cursor = list.nextCursor, !list.isRefreshing,
                list.tail == .idle || (intent == .retryMore && list.tail == .failed)
            else { return }
            read(cursor, policy: .singleFlight, store: store) { result in
                switch result {
                case .success(let page): event(.moreLoaded(after: cursor, page))
                case .failure: event(.moreFailed)
                }
            } started: {
                event(.moreStarted)
            }
        case .refresh:
            // 첫 조회 중이거나 첫 조회가 실패했으면 다시 읽을 목록이 없습니다.
            guard case .loaded = state.content else { return }
            read(nil, policy: .restart, store: store) { result in
                switch result {
                case .success(let page): event(.loaded(page))
                case .failure: event(.refreshFailed)
                }
            } started: {
                event(.refreshStarted)
            } failed: {
                refreshFailed
            }
        case .leave:
            store.cancel(ReadTask())
            store.dispatch(event(.cancelled))
        }
    }

    private func read<Intent: Sendable, Event: Sendable, State, Effect: Sendable>(
        _ cursor: CreditHistoryCursor?,
        policy: LaunchPolicy,
        store: MviStore<Intent, Event, State, Effect>,
        finished: @escaping @Sendable (DomainResult<CreditTransactionPage>) -> Event,
        started: () -> Event,
        failed: (() -> Effect)? = nil
    ) {
        let failureEffect = failed?()
        let launched = store.launch(ReadTask(), policy: policy) { [reader] output throws(CancellationError) in
            let result = try await reader.transactions(after: cursor)
            await output.send(finished(result))
            if case .failure = result, let failureEffect {
                await output.emit(failureEffect)
            }
        }
        guard launched else { return }
        // 시작 Event를 작업 안이 아니라 여기서 보내야 결과 Event보다 늦게 반영되지 않습니다.
        store.dispatch(started())
    }

    private struct ReadTask: Hashable, Sendable {}
}
