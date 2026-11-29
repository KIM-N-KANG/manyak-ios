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

/// 이프 내역 목록입니다. 골격, 첫 조회 실패, 빈 상태, 행과 다음 페이지 자리를 상태만 보고 그립니다.
///
/// 당겨서 새로고침은 `onRefresh`를 넘긴 쪽에만 두고, 행이 그려진 상태에만 붙입니다.
public struct ManyakCreditHistoryList: View {
    @Environment(\.manyakTheme) private var theme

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
        switch model {
        case .loading:
            CreditHistorySkeleton()
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.compact)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .failed:
            ManyakLoadFailedView(
                message: String(localized: "credit_history_load_failed", bundle: .module),
                onRetry: onRetry
            )
        case .loaded(let rows, _, _) where rows.isEmpty:
            Text(String(localized: "credit_history_empty", bundle: .module))
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.textSubtle)
                .multilineTextAlignment(.center)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.block)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .loaded(let rows, let tail, let loadsMoreAtEnd):
            if let onRefresh {
                rowList(rows, tail: tail, loadsMoreAtEnd: loadsMoreAtEnd)
                    .manyakRefreshable(action: onRefresh)
            } else {
                rowList(rows, tail: tail, loadsMoreAtEnd: loadsMoreAtEnd)
            }
        }
    }

    private func rowList(
        _ rows: [ManyakCreditHistoryRowModel],
        tail: ManyakCreditHistoryListModel.Tail,
        loadsMoreAtEnd: Bool
    ) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // 원장 행에는 고유 식별자가 없습니다. 목록은 뒤에 붙거나 통째로 바뀌기만 해서 순서를 식별자로 씁니다.
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    ManyakCreditHistoryRow(row)
                }
                if loadsMoreAtEnd {
                    // 행 수가 바뀔 때마다 새 표지가 되어, 붙은 페이지가 짧아 끝이 계속 보여도 다음 페이지를 이어 읽습니다.
                    // 행 순서와 같은 정수를 쓰면 같은 식별자의 행이 그려지지 않으므로 따로 타입을 둡니다.
                    Color.clear
                        .frame(height: 0)
                        .id(EndMarker(rowCount: rows.count))
                        .onAppear(perform: onReachEnd)
                }
                CreditHistoryTail(tail: tail, onRetry: onRetryMore)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.compact)
            .padding(.bottom, theme.spacing.screenBottom)
        }
    }
}

/// 목록 끝 표지의 식별자입니다.
private struct EndMarker: Hashable {
    let rowCount: Int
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
        .padding(.vertical, theme.spacing.compact)
        .accessibilityElement(children: .combine)
    }
}

/// 첫 페이지를 기다리는 동안 행 자리에 두는 골격입니다. 조각 높이는 실제 행의 글자 크기를 따릅니다.
private struct CreditHistorySkeleton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let rowCount = 8

    var body: some View {
        let reasonHeight = theme.typography.bodyLargeStrong.metrics(for: dynamicTypeSize).size
        let dateHeight = theme.typography.bodySmall.metrics(for: dynamicTypeSize).size
        ManyakSkeleton {
            VStack(spacing: 0) {
                ForEach(0..<Self.rowCount, id: \.self) { _ in
                    HStack(spacing: theme.spacing.compact) {
                        VStack(alignment: .leading, spacing: theme.spacing.inline) {
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: reasonHeight, maxHeight: reasonHeight)
                                .overlay(alignment: .leading) {
                                    GeometryReader { proxy in
                                        ManyakSkeletonBlock()
                                            .frame(
                                                width: proxy.size.width
                                                    * theme.sizes.creditHistoryReasonSkeletonWidthRatio
                                            )
                                    }
                                }
                            ManyakSkeletonBlock()
                                .frame(width: theme.sizes.creditHistoryDateSkeletonWidth, height: dateHeight)
                        }
                        ManyakSkeletonBlock()
                            .frame(width: theme.sizes.creditHistoryAmountSkeletonWidth, height: reasonHeight)
                    }
                    .padding(.vertical, theme.spacing.compact)
                }
            }
        }
    }
}

/// 목록 아래 다음 페이지 자리입니다. 읽는 중에는 진행 표시, 실패하면 기존 목록 아래에 다시 시도를 둡니다.
private struct CreditHistoryTail: View {
    @Environment(\.manyakTheme) private var theme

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
                .padding(.vertical, theme.spacing.component)
        case .failed:
            ManyakTextButton(String(localized: "common_retry", bundle: .module), action: onRetry)
                .frame(maxWidth: .infinity)
                .padding(.vertical, theme.spacing.component)
        }
    }
}
