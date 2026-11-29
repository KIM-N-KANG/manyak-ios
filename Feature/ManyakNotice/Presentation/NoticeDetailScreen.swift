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
    @Environment(\.manyakTheme) private var theme

    let onBackToList: () -> Void

    var body: some View {
        VStack(spacing: theme.spacing.component) {
            Text(NoticeText.notFound)
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.text)
            Text(NoticeText.notFoundDescription)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            ManyakButton(NoticeText.backToList, role: .neutral, action: onBackToList)
                .padding(.top, theme.spacing.inline)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, theme.spacing.gutter)
    }
}

private struct NoticeDetailSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: theme.spacing.component) {
                block(0.8, height: theme.sizes.icon)
                block(0.3, height: theme.sizes.iconTiny)
                ForEach(Array([1.0, 1.0, 0.9, 0.65].enumerated()), id: \.offset) { _, fraction in
                    block(fraction, height: theme.sizes.iconSmall)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.block)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement()
        .accessibilityLabel(NoticeText.loading)
    }

    private func block(_ fraction: CGFloat, height: CGFloat) -> some View {
        ManyakSkeletonBlock()
            .frame(height: height)
            .containerRelativeFrame(.horizontal) { width, _ in width * fraction }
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
