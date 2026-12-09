import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 홈 탭 루트입니다. 서버가 준 순서로 섹션을 쌓고 섹션마다 카드를 가로로 넘겨 봅니다.
///
/// 탭에 돌아와도 다시 읽지 않고 당겨서 새로고침으로만 서버와 맞춥니다. 맨 아래에 앱이 넘긴 사업자 정보 푸터를 두고 첫 로딩 중에는 두지 않습니다.
/// 탭 루트 헤더는 앱이 붙입니다.
public struct HomeScreen<Footer: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: HomeStore
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    private let onOpenStory: (String) -> Void
    private let footer: Footer

    public init(store: HomeStore, onOpenStory: @escaping (String) -> Void, @ViewBuilder footer: () -> Footer) {
        _store = State(wrappedValue: store)
        self.onOpenStory = onOpenStory
        self.footer = footer()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .onGeometryChange(for: CGSize.self, of: \.size) { size in
                width = size.width.isFinite ? size.width : 0
                height = size.height.isFinite ? size.height : 0
            }
            .onAppear { store.send(.appeared) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .openStory(let storyId): onOpenStory(storyId)
                    case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                    }
                }
            }
    }

    /// 처음 화면에 두 장과 셋째 카드의 앞 8pt가 보이는 폭입니다.
    private var cardWidth: CGFloat {
        max(0, (width - theme.spacing.gutter * 2 - theme.spacing.compact) / 2)
    }

    @ViewBuilder
    private var content: some View {
        let state = store.state
        switch state.content {
        case .sections:
            ScrollView {
                // 세로 스크롤 뷰는 여러 자식 사이에 기본 간격을 넣습니다. 푸터가 자기 위 간격을 가지므로 한 묶음으로 둡니다.
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: theme.spacing.block) {
                        ForEach(state.sections) { section in
                            HomeSectionRow(
                                section: section,
                                cardWidth: cardWidth,
                                refreshes: state.refreshes,
                                onTap: { store.send(.storyTapped(storyId: $0.id, position: $1)) },
                                onImpressed: {
                                    store.send(.storyImpressed(sectionId: section.id, storyId: $0.id, position: $1))
                                }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    footer
                }
            }
            .manyakRefreshable { [store] in await pullToRefresh(store) }
        case .loading:
            // 푸터를 두지 않습니다. 골격 아래 화면 끝에 붙여 두면 섹션이 오는 순간 목록 밑으로 사라져 깜빡여 보입니다.
            ScrollView {
                // 폭을 재기 전 0 폭으로 비율 사각형을 그리면 스크롤 뷰 크기가 계산되지 않아 앱이 멈춥니다.
                if cardWidth > 0 {
                    HomeSkeleton(cardWidth: cardWidth)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        case .failed, .empty:
            // 안내 아래 화면 끝에 같은 푸터를 둡니다. 화면보다 길면 스크롤합니다.
            ScrollView {
                VStack(spacing: 0) {
                    placeholder(state.content)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    footer
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: height, alignment: .top)
            }
        }
    }

    @ViewBuilder
    private func placeholder(_ content: HomeContent) -> some View {
        if content == .failed {
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
        } else {
            ManyakContentUnavailableView(HomeText.storiesEmpty)
        }
    }
}

/// 섹션 하나입니다. 이름 한 줄 아래 카드를 손으로 끌어 넘기고 손을 떼면 카드 앞 끝에 맞춰 멈춥니다. 가장자리 페이드는 없습니다.
///
/// 상세에서 돌아오면 넘기던 위치를 두고, 당겨서 새로고침으로 섹션을 받으면 첫 카드로 되돌립니다.
private struct HomeSectionRow: View {
    @Environment(\.manyakTheme) private var theme
    /// 카드의 보임은 가장 가까운 가로 줄 기준이라 세로로 화면 밖인 섹션도 보인다고 할 수 있습니다. 줄이 세로로도 보일 때만 셉니다.
    @State private var isRowVisible = false
    @State private var position = ScrollPosition(edge: .leading)

    let section: HomeSection
    let cardWidth: CGFloat
    /// 당겨서 새로고침으로 섹션을 받은 횟수입니다.
    let refreshes: Int
    let onTap: (StorySummary, Int) -> Void
    let onImpressed: (StorySummary, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            Text(section.name)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, theme.spacing.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: theme.spacing.compact) {
                    ForEach(Array(section.stories.enumerated()), id: \.offset) { position, story in
                        HomeStoryCard(story: story) { onTap(story, position) }
                            .frame(width: cardWidth)
                            .modifier(
                                HomeImpression(storyId: story.id, isRowVisible: isRowVisible) {
                                    onImpressed(story, position)
                                }
                            )
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, theme.spacing.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition($position)
            .onChange(of: refreshes) { position.scrollTo(edge: .leading) }
            .onScrollVisibilityChange(threshold: 0.5) { isRowVisible = $0 }
        }
    }
}

/// 카드가 절반 넘게 1초 동안 보이면 노출로 셉니다. 가로 줄 안의 노출도 같은 기준입니다.
///
/// 카드 자리는 순번으로 지켜지므로 새로고침으로 같은 자리에 다른 스토리가 들어오면 그 스토리를 새로 셉니다.
private struct HomeImpression: ViewModifier {
    let storyId: String
    let isRowVisible: Bool
    let onImpressed: () -> Void

    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.5) { isVisible = $0 }
            .task(id: VisibleStory(storyId: storyId, isVisible: isVisible && isRowVisible)) {
                guard isVisible, isRowVisible else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                onImpressed()
            }
    }
}

private struct VisibleStory: Equatable {
    let storyId: String
    let isVisible: Bool
}

/// 당겨서 새로고침 표시자는 그 뒤에 시작한 조회가 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: HomeStore) async {
    let completions = store.state.loadCompletions
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.loadCompletions > completions }) where done {
        return
    }
}
