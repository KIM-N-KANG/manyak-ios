import ManyakCommon
import ManyakDesignSystem

extension ManyakCreditHistoryListModel {
    /// 내역 상태를 목록이 그릴 문구로 바꿉니다. 사유 라벨, 날짜와 부호는 내역 줄 문구가 붙입니다.
    init(_ state: CreditHistoryState) {
        switch state.content {
        case .loading:
            self = .loading
        case .failed:
            self = .failed
        case .loaded(let list):
            self = .loaded(
                rows: list.items.map(ManyakCreditHistoryRowModel.init),
                tail: Tail(list.tail),
                loadsMoreAtEnd: list.loadsMoreAtEnd
            )
        }
    }
}

extension CreditHistoryState {
    /// 내역 행이 그려진 상태입니다. 충전 화면은 이때만 내역을 당겨서 새로고침합니다.
    var hasRows: Bool {
        if case .loaded(let list) = content { !list.items.isEmpty } else { false }
    }
}

extension ManyakCreditHistoryListModel.Tail {
    fileprivate init(_ tail: CreditHistoryState.Tail) {
        switch tail {
        case .idle: self = .idle
        case .loading: self = .loading
        case .failed: self = .failed
        }
    }
}

extension ManyakCreditHistoryRowModel {
    init(_ transaction: CreditTransaction) {
        self.init(
            reason: transaction.reasonLabel,
            subtitle: transaction.subtitle,
            dateLine: transaction.dateLine,
            amount: transaction.amountText,
            isEarned: transaction.isEarned
        )
    }
}
