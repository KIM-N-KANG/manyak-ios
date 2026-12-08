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
