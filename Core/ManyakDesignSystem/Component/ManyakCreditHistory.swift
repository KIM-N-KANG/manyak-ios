import SwiftUI

/// 이프 내역 행 하나가 그릴 문구입니다. 쓰는 쪽이 내역 줄에서 붙여 넘깁니다.
public struct ManyakCreditHistoryRowModel: Equatable, Sendable {
    public var reason: String
    /// 대상 스토리 제목입니다. 제목 줄이 없는 사유면 `nil`입니다.
    public var subtitle: String?
    public var dateLine: String
    /// 부호를 붙인 증감량입니다.
    public var amount: String
    /// 획득이면 증감량을 강조색으로 둡니다.
    public var isEarned: Bool

    public init(reason: String, subtitle: String?, dateLine: String, amount: String, isEarned: Bool) {
        self.reason = reason
        self.subtitle = subtitle
        self.dateLine = dateLine
        self.amount = amount
        self.isEarned = isEarned
    }
}

/// 이프 내역 목록이 그릴 상태입니다. 충전 화면의 내역 탭과 채팅 메뉴의 이프 내역이 같은 값을 넘깁니다.
public enum ManyakCreditHistoryListModel: Equatable, Sendable {
    /// 첫 페이지를 기다립니다.
    case loading
    /// 첫 페이지를 받지 못했습니다.
    case failed
    /// `loadsMoreAtEnd`가 `true`일 때만 목록 끝에 닿으면 다음 페이지를 읽습니다.
    case loaded(rows: [ManyakCreditHistoryRowModel], tail: Tail, loadsMoreAtEnd: Bool)

    /// 목록 아래 다음 페이지 자리입니다.
    public enum Tail: Equatable, Sendable {
        case idle
        case loading
        case failed
    }
}

/// 이프 내역 목록입니다. 행은 `ManyakCreditHistoryRows`가 그리고 이 목록은 그것을 피드 목록에 담습니다.
///
/// 당겨서 새로고침은 `onRefresh`를 넘긴 쪽에만 두고, 행이 그려진 상태에만 붙입니다.
public struct ManyakCreditHistoryList: View {
    @State private var visibleHeight: CGFloat = 0

    private let model: ManyakCreditHistoryListModel
    private let onRetry: () -> Void
    private let onReachEnd: () -> Void
    private let onRetryMore: () -> Void
    private let onRefresh: (@Sendable () async -> Void)?

    /// - Parameters:
    ///   - onRetry: 첫 조회 실패 자리의 다시 시도입니다.
    ///   - onReachEnd: 목록 끝에 닿았습니다. 다음 페이지를 읽을 수 있을 때만 부릅니다.
    ///   - onRetryMore: 다음 페이지 실패 뒤 목록 아래의 다시 시도입니다.
    ///   - onRefresh: 당겨서 새로고침입니다. 자기 새로고침 버튼을 두는 화면은 `nil`을 넘깁니다.
    public init(
        _ model: ManyakCreditHistoryListModel,
        onRetry: @escaping () -> Void,
        onReachEnd: @escaping () -> Void,
        onRetryMore: @escaping () -> Void,
        onRefresh: (@Sendable () async -> Void)? = nil
    ) {
        self.model = model
        self.onRetry = onRetry
        self.onReachEnd = onReachEnd
        self.onRetryMore = onRetryMore
        self.onRefresh = onRefresh
    }

    public var body: some View {
        let list = List {
            ManyakCreditHistoryRows(
                model,
                stateHeight: visibleHeight,
                onRetry: onRetry,
                onReachEnd: onReachEnd,
                onRetryMore: onRetryMore
            )
        }
        .manyakFeedList()
        .onScrollGeometryChange(for: CGFloat.self, of: \.manyakVisibleHeight) { _, height in
            visibleHeight = height
        }
        if let onRefresh, model.showsRows {
            list.manyakRefreshable(action: onRefresh)
        } else {
            list
        }
    }
}

/// 이프 내역 목록의 행입니다. 골격, 첫 조회 실패, 빈 상태, 행과 다음 페이지 자리를 상태만 보고 그립니다.
///
/// `List` 안에 둡니다. 다른 행 아래에 이어 둘 수 있어 충전 화면은 잔액과 세그먼트 행 아래에 둡니다.
public struct ManyakCreditHistoryRows: View {
    private let model: ManyakCreditHistoryListModel
    private let stateHeight: CGFloat
    private let onRetry: () -> Void
    private let onReachEnd: () -> Void
    private let onRetryMore: () -> Void

    /// - Parameters:
    ///   - stateHeight: 첫 조회 실패와 빈 상태 안내를 가운데에 둘 높이입니다. 목록에서 이 행들이 쓸 수 있는 남은 높이입니다.
    ///   - onRetry: 첫 조회 실패 자리의 다시 시도입니다.
    ///   - onReachEnd: 목록 끝에 닿았습니다. 다음 페이지를 읽을 수 있을 때만 부릅니다.
    ///   - onRetryMore: 다음 페이지 실패 뒤 목록 아래의 다시 시도입니다.
    public init(
        _ model: ManyakCreditHistoryListModel,
        stateHeight: CGFloat,
        onRetry: @escaping () -> Void,
        onReachEnd: @escaping () -> Void,
        onRetryMore: @escaping () -> Void
    ) {
        self.model = model
        self.stateHeight = stateHeight
        self.onRetry = onRetry
        self.onReachEnd = onReachEnd
        self.onRetryMore = onRetryMore
    }

    public var body: some View {
        switch model {
        case .loading:
            CreditHistorySkeleton()
        case .failed:
            ManyakLoadFailedView(
                message: String(localized: "credit_history_load_failed", bundle: .module),
                onRetry: onRetry
            )
            .manyakStateRow(height: stateHeight)
        case .loaded(let rows, _, _) where rows.isEmpty:
            ManyakContentUnavailableView(String(localized: "credit_history_empty", bundle: .module))
                .manyakStateRow(height: stateHeight)
        case .loaded(let rows, let tail, let loadsMoreAtEnd):
            // 원장 행에는 고유 식별자가 없습니다. 목록은 뒤에 붙거나 통째로 바뀌기만 해서 순서를 식별자로 씁니다.
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                let readsMore = loadsMoreAtEnd && index == rows.count - 1
                ManyakCreditHistoryRow(row)
                    .manyakFeedRow()
                    // 마지막 행이 보일 때 다음 페이지를 읽습니다. 보이는 채로 새로고침이 끝나 다시 읽을 수 있게 되어도 부릅니다.
                    .onAppear { if readsMore { onReachEnd() } }
                    .onChange(of: readsMore) { _, isEnd in
                        if isEnd { onReachEnd() }
                    }
            }
            if tail != .idle {
                CreditHistoryTail(tail: tail, onRetry: onRetryMore)
                    .manyakFeedRow()
            }
        }
    }
}

extension ManyakCreditHistoryListModel {
    /// 내역 행이 그려진 상태입니다. 당겨서 새로고침은 이 상태에만 둡니다.
    public var showsRows: Bool {
        if case .loaded(let rows, _, _) = self { !rows.isEmpty } else { false }
    }
}

/// 내역 행입니다. 왼쪽에 사유, 대상 제목과 날짜, 오른쪽에 증감량을 두고 VoiceOver는 이 순서로 한 요소로 읽습니다.
public struct ManyakCreditHistoryRow: View {
    @Environment(\.manyakTheme) private var theme

    private let row: ManyakCreditHistoryRowModel

    public init(_ row: ManyakCreditHistoryRowModel) {
        self.row = row
    }

    public var body: some View {
        HStack(spacing: theme.spacing.compact) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(row.reason)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .lineLimit(1)
                }
                Text(row.dateLine)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtlest)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.amount)
                .monospacedDigit()
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(row.isEarned ? theme.colors.textBrand : theme.colors.text)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// 첫 페이지를 기다리는 동안의 골격입니다. 실제 행에 자리 표시 값을 넣어 그려 불러온 뒤 행이 같은 자리에 놓입니다.
/// 내역은 대부분 대상 스토리가 있는 사용이라 제목 줄이 있는 행으로 둡니다.
private struct CreditHistorySkeleton: View {
    private static let rowCount = 8
    private static let placeholder = ManyakCreditHistoryRowModel(
        reason: "채팅 전송",
        subtitle: "스토리 제목 자리",
        dateLine: "2026-01-01",
        amount: "-20",
        isEarned: false
    )

    var body: some View {
        ForEach(0..<Self.rowCount, id: \.self) { _ in
            ManyakSkeleton {
                ManyakCreditHistoryRow(Self.placeholder)
                    .manyakSkeletonPlaceholder()
            }
            .manyakFeedRow()
        }
    }
}

/// 목록 아래 다음 페이지 자리입니다. 읽는 중에는 진행 표시, 실패하면 기존 목록 아래에 다시 시도를 둡니다.
private struct CreditHistoryTail: View {
    let tail: ManyakCreditHistoryListModel.Tail
    let onRetry: () -> Void

    var body: some View {
        switch tail {
        case .idle:
            EmptyView()
        case .loading:
            ManyakProgressView()
                .manyakAppearsAfterDelay()
                .frame(maxWidth: .infinity)
        case .failed:
            ManyakTextButton(String(localized: "common_retry", bundle: .module), action: onRetry)
                .frame(maxWidth: .infinity)
        }
    }
}
