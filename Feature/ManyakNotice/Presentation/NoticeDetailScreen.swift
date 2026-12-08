import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 공지 상세입니다. 본문은 평문이라 줄바꿈만 살려 그대로 그립니다.
public struct NoticeDetailScreen: View {
    @Environment(\.manyakTheme) private var theme
    @State private var store: NoticeDetailStore
    private let onBackToList: () -> Void

    public init(store: NoticeDetailStore, onBackToList: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onBackToList = onBackToList
    }

    public var body: some View {
        Group {
            switch store.state.load {
            case .loading:
                NoticeDetailSkeleton()
            case .notFound:
                NoticeNotFound(onBackToList: onBackToList)
            case .failed:
                ManyakLoadFailedView(message: NoticeText.loadFailed) { store.send(.retry) }
            case .loaded(let detail):
                NoticeDetailContent(detail: detail)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
        .navigationTitle(NoticeText.title)
        .toolbarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
    }
}

struct NoticeDetailContent: View {
    @Environment(\.manyakTheme) private var theme

    let detail: NoticeDetail

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.component) {
                if let tag = detail.tag {
                    NoticeTagBadge(tag: tag, isLarge: true)
                }
                Text(detail.title)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                if let publishedAt = detail.publishedAt {
                    HStack(spacing: theme.spacing.component) {
                        Text(NoticeText.publishedAt(publishedAt))
                        if let updatedAt = detail.shownUpdatedAt {
                            Text(NoticeText.updatedAt(updatedAt))
                        }
                    }
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                }
                // 서버 본문을 Markdown으로 해석하지 않도록 문자열 그대로 넘깁니다.
                Text(verbatim: detail.body)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.text)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.block)
        }
    }
}

private struct NoticeNotFound: View {
    let onBackToList: () -> Void

    var body: some View {
        ManyakContentUnavailableView(NoticeText.notFound, description: NoticeText.notFoundDescription) {
            ManyakButton(NoticeText.backToList, role: .neutral, action: onBackToList)
        }
    }
}

/// 상세를 받기 전의 골격입니다. 본문과 같은 배치에 자리 표시 값을 넣어 그려 불러온 뒤 줄이 같은 자리에 놓입니다.
private struct NoticeDetailSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.component) {
                    NoticeTagBadge(tag: .update, isLarge: true)
                        .manyakSkeletonShape(theme.shapes.pill)
                    Text(verbatim: "공지 제목 자리입니다")
                        .manyakTextStyle(theme.typography.titleLarge)
                    Text(verbatim: "2026. 1. 1.")
                        .manyakTextStyle(theme.typography.bodySmall)
                    Text(verbatim: "공지 본문의 첫 줄 자리입니다 공지 본문의\n공지 본문의 둘째 줄 자리입니다 공지\n셋째 줄 자리입니다")
                        .manyakTextStyle(theme.typography.bodyLarge)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.block)
            }
            .manyakSkeletonPlaceholder()
        }
        .accessibilityElement()
        .accessibilityLabel(NoticeText.loading)
    }
}

#Preview {
    NoticeDetailContent(
        detail: NoticeDetail(
            id: "n1",
            title: "서비스 점검 안내",
            tag: .maintenance,
            body: "점검 시간\n오전 2시부터 4시까지",
            publishedAt: .now.addingTimeInterval(-2 * 24 * 60 * 60),
            updatedAt: .now
        )
    )
    .manyakTheme()
}
