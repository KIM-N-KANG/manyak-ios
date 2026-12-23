import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 차단 목록입니다. 최근에 차단한 순서이고 끝에 가까워지면 다음 페이지를 이어 붙입니다. 해제는 확인 없이 바로 합니다.
public struct BlockedAuthorListScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: BlockedAuthorListStore

    public init(store: BlockedAuthorListStore) {
        _store = State(wrappedValue: store)
    }

    public var body: some View {
        BlockedAuthorListContent(
            state: store.state,
            onRetry: { store.send(.retry) },
            onReachEnd: { store.send(.reachEnd) },
            onRetryMore: { store.send(.retryMore) },
            onUnblock: { store.send(.unblock(id: $0)) }
        )
        .navigationTitle(MyText.blockedAuthors)
        .toolbarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .unblocked: toast?.show(MyText.unblocked, length: .short)
                case .unblockFailed: toast?.show(MyText.unblockFailed, length: .short)
                }
            }
        }
    }
}

struct BlockedAuthorListContent: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: BlockedAuthorListState
    let onRetry: () -> Void
    let onReachEnd: () -> Void
    let onRetryMore: () -> Void
    let onUnblock: (String) -> Void

    var body: some View {
        Group {
            switch state.load {
            case .loading:
                BlockedAuthorListSkeleton()
            case .failed:
                ManyakLoadFailedView(
                    message: MyText.blockedAuthorsLoadFailed,
                    retryTitle: MyText.retry,
                    onRetry: onRetry
                )
            case .loaded where state.isEmpty:
                ManyakContentUnavailableView(MyText.blockedAuthorsEmpty)
            case .loaded:
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private var list: some View {
        List {
            ForEach(state.authors) { author in
                BlockedAuthorRow(author: author, isUnblocking: state.unblocking.contains(author.id)) {
                    onUnblock(author.id)
                }
                .manyakFeedRow()
            }
            if state.loadMoreFailed {
                ManyakLoadMoreRetry(onRetry: onRetryMore)
                    .manyakFeedRow()
            } else if state.nextCursor != nil {
                // 항목을 해제해 목록이 짧아져도 이 행이 보이면 이어 읽습니다. 조회가 끝나면 새 행으로 다시 부릅니다.
                ManyakProgressView()
                    .frame(maxWidth: .infinity)
                    .manyakFeedRow()
                    .onAppear(perform: onReachEnd)
                    .id(state.finishedLoads)
            }
        }
        .manyakFeedList()
        .animation(
            reduceMotion ? nil : .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000),
            value: state.authors
        )
    }
}

/// 원형 이미지, 닉네임과 차단한 날짜, 차단 해제 버튼입니다. 접근성 크기에서는 버튼을 아래 줄로 내립니다.
private struct BlockedAuthorRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let author: BlockedAuthor
    let isUnblocking: Bool
    /// 원형 이미지와 버튼을 골격 조각으로 바꿉니다. 글자는 목록이 한 번에 바꿉니다.
    var isSkeleton = false
    let onUnblock: () -> Void

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.component))
            : AnyLayout(HStackLayout(spacing: theme.spacing.component))
        layout {
            HStack(spacing: theme.spacing.component) {
                if isSkeleton {
                    BlockedAuthorAvatar(url: nil).manyakSkeletonShape(Circle())
                } else {
                    BlockedAuthorAvatar(url: author.profileImageURL)
                }
                VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                    Text(author.nickname)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                    if let blockedAt = author.blockedAt {
                        Text(SeoulDate.dayString(from: blockedAt))
                            .manyakTextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if isSkeleton {
                unblockButton.manyakSkeletonShape(Capsule())
            } else {
                unblockButton
            }
        }
    }

    private var unblockButton: some View {
        ManyakButton(
            MyText.unblock,
            role: .neutral,
            isInProgress: isUnblocking,
            controlSize: .small,
            action: onUnblock
        )
        .fixedSize()
        .accessibilityLabel(MyText.unblockAccessibility(author.nickname))
    }
}

/// 이미지가 없거나 읽지 못하면 마냑 심벌을 넣은 원을 보입니다.
private struct BlockedAuthorAvatar: View {
    @Environment(\.manyakTheme) private var theme

    let url: URL?
    /// 배경이 투명한 이미지 뒤로 심벌이 비치지 않게 이미지를 받으면 심벌을 뺍니다.
    @State private var isLoaded = false

    var body: some View {
        ZStack {
            theme.colors.backgroundNeutral
            Image(ManyakIcon.manyakSymbol)
                .resizable()
                .scaledToFit()
                .frame(width: theme.sizes.logo, height: theme.sizes.logo)
                .foregroundStyle(theme.colors.textDisabled)
                .opacity(isLoaded ? 0 : 1)
            if let url {
                ManyakRemoteImage(url: url, onLoad: { _ in isLoaded = true })
            }
        }
        .frame(width: theme.sizes.listAvatar, height: theme.sizes.listAvatar)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// 첫 페이지를 기다리는 동안의 골격입니다. 실제 행에 자리 표시 값을 넣어 그려 불러온 뒤 행이 같은 자리에 놓입니다.
private struct BlockedAuthorListSkeleton: View {
    var body: some View {
        ManyakSkeleton {
            List(0..<8, id: \.self) { index in
                BlockedAuthorRow(
                    author: BlockedAuthor(
                        id: String(index),
                        nickname: "제작자 이름",
                        profileImageURL: nil,
                        blockedAt: .distantPast
                    ),
                    isUnblocking: false,
                    isSkeleton: true,
                    onUnblock: {}
                )
                .manyakFeedRow()
            }
            .manyakFeedList()
            .manyakSkeletonPlaceholder()
        }
        .accessibilityElement()
        .accessibilityLabel(MyText.blockedAuthorsLoading)
    }
}
