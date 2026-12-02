import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 스토리 검색 화면입니다. 탐색 탭 스택에 쌓이고 입력은 시스템 검색창입니다.
///
/// 검색 전에는 최근 검색어와 대표 장르를, 검색 뒤에는 탐색과 같은 타일 그리드를 보입니다. 입력 중에는 찾지 않고 키보드의
/// 검색 키나 칩으로 제출할 때만 찾습니다. 상세에서 돌아와도 입력, 제출한 검색어, 결과와 위치가 남습니다.
public struct StorySearchScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: StorySearchStore
    /// 입력 중인 글자입니다. 제출할 때만 Store로 갑니다.
    @State private var input = ""
    @State private var hasFocusedOnOpen = false
    @State private var position = ScrollPosition(edge: .top)
    @FocusState private var isInputFocused: Bool
    private let onOpenStory: (String) -> Void

    public init(store: StorySearchStore, onOpenStory: @escaping (String) -> Void) {
        _store = State(wrappedValue: store)
        self.onOpenStory = onOpenStory
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .navigationBarTitleDisplayMode(.inline)
            // 하위 화면은 탭 바를 숨기므로 기본 위치(아래 막대)에서는 검색창이 사라집니다. 막대 아래 칸에 늘 둡니다.
            .searchable(
                text: $input,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(HomeText.searchPlaceholder)
            )
            .searchFocused($isInputFocused)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(of: .search, submitInput)
            .onChange(of: input) { _, value in
                let clamped = Self.clamped(value)
                if clamped != value { input = clamped }
                // 시스템 지우기와 취소는 글자를 비우므로 검색 전 화면으로 돌아갑니다. 제출이 아직 처리되기 전일 수 있어
                // 검색어 유무를 보지 않고 보냅니다.
                if clamped.isEmpty { store.send(.clear) }
            }
            .onAppear {
                store.send(.appeared)
                // 처음 열 때만 입력에 초점을 둡니다. 상세에서 돌아오면 키보드를 다시 올리지 않습니다.
                if !hasFocusedOnOpen {
                    hasFocusedOnOpen = true
                    #if DEBUG
                        // 누르기와 입력 도구 없이 결과 화면을 캡처하도록 `-debugSearchQuery "<검색어>"`로 한 번 제출합니다.
                        if let query = UserDefaults.standard.string(forKey: "debugSearchQuery") {
                            input = query
                            submitInput()
                            return
                        }
                    #endif
                    if store.state.query == nil { isInputFocused = true }
                }
            }
            .onChange(of: store.state.searchNumber) { position.scrollTo(edge: .top) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .queryTooShort: toast?.show(HomeText.searchQueryTooShort, length: .short)
                    case .openStory(let storyId): onOpenStory(storyId)
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let state = store.state
        switch state.content {
        case .home:
            ScrollView {
                StorySearchHome(
                    recentTerms: state.recentTerms,
                    featuredGenres: state.featuredGenres,
                    onSubmit: submitChip,
                    onRemoveRecent: { store.send(.removeRecent($0)) },
                    onClearRecent: { store.send(.clearRecent) }
                )
            }
            .scrollDismissesKeyboard(.interactively)
        case .loading:
            StoryTileGridSkeleton()
        case .failed:
            ManyakLoadFailedView(message: HomeText.searchLoadFailed) { store.send(.retry) }
        case .empty:
            ManyakContentUnavailableView(HomeText.searchEmpty)
        case .grid:
            ScrollView {
                StoryTileGrid(
                    stories: state.items,
                    trailingSkeletonCount: state.trailingSkeletonCount,
                    loadMoreFailed: state.more == .failed,
                    onItemAppeared: { store.send(.itemAppeared(index: $0)) },
                    onImpressed: { store.send(.storyImpressed(storyId: $0.id, position: $1)) },
                    onTap: { store.send(.storyTapped(storyId: $0.id, position: $1)) },
                    onRetryMore: { store.send(.retryMore) }
                )
            }
            .scrollPosition($position)
            .scrollDismissesKeyboard(.interactively)
            // 표지 그림이 막대 뒤로 지나가는 목록이라 위쪽은 막대 높이에서 끊기는 hard 모양입니다. 앱 기본 soft는
            // 흐림이 막대 아래 카드까지 번져 화면 위가 뿌옇게 보입니다.
            .scrollEdgeEffectStyle(.hard, for: .top)
        }
    }

    /// 서버 상한(UTF-16 100자)을 넘으면 넘는 글자를 버립니다. 글자 하나를 반으로 자르지 않습니다.
    static func clamped(_ value: String) -> String {
        guard value.utf16.count > StorySearchStore.maximumQueryLength else { return value }
        var result = ""
        for character in value {
            guard result.utf16.count + character.utf16.count <= StorySearchStore.maximumQueryLength else { break }
            result.append(character)
        }
        return result
    }

    private func submitInput() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // 짧으면 입력과 키보드를 그대로 두고 Store가 길이를 안내합니다.
        if StorySearchStore.isSearchable(trimmed) {
            input = trimmed
            isInputFocused = false
        }
        store.send(.submit(trimmed))
    }

    private func submitChip(_ term: String) {
        input = term
        isInputFocused = false
        store.send(.submit(term))
    }
}

/// 검색 전 화면입니다. 최근 검색어와 대표 장르 구역을 두고 비어 있는 구역은 숨깁니다.
private struct StorySearchHome: View {
    @Environment(\.manyakTheme) private var theme

    let recentTerms: [String]
    let featuredGenres: [String]
    let onSubmit: (String) -> Void
    let onRemoveRecent: (String) -> Void
    let onClearRecent: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            if !recentTerms.isEmpty {
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    HStack {
                        sectionTitle(HomeText.searchRecentTitle)
                        Spacer(minLength: theme.spacing.compact)
                        Button(action: onClearRecent) {
                            Text(HomeText.searchRecentClear)
                                .manyakTextStyle(theme.typography.labelSmall)
                                .foregroundStyle(theme.colors.textSubtle)
                                .manyakMinimumTouchTarget()
                        }
                        .buttonStyle(.borderless)
                    }
                    ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.component)
                    {
                        ForEach(recentTerms, id: \.self) { term in
                            RecentSearchChip(
                                term: term,
                                onSubmit: { onSubmit(term) },
                                onRemove: { onRemoveRecent(term) }
                            )
                        }
                    }
                }
            }
            if !featuredGenres.isEmpty {
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    sectionTitle(HomeText.searchGenreTitle)
                    ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.component)
                    {
                        ForEach(featuredGenres, id: \.self) { genre in
                            Button {
                                onSubmit(genre)
                            } label: {
                                SearchChipLabel(text: genre)
                            }
                            .searchChipStyle()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.compact)
        .padding(.bottom, theme.spacing.gutter)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .manyakTextStyle(theme.typography.titleMediumStrong)
            .foregroundStyle(theme.colors.text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 칩 글자입니다. 캡슐 바탕, 높이와 눌림은 시스템 버튼 스타일이 줍니다.
private struct SearchChipLabel: View {
    @Environment(\.manyakTheme) private var theme

    let text: String
    var maxWidth: CGFloat?

    var body: some View {
        Text(text)
            .manyakTextStyle(theme.typography.bodyMedium)
            .foregroundStyle(theme.colors.text)
            .lineLimit(1)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .fixedSize(horizontal: maxWidth == nil, vertical: false)
    }
}

extension View {
    /// 검색 칩의 시스템 캡슐 버튼 스타일입니다. 바탕은 글자색의 옅은 채움이고 터치 영역은 44pt까지 넓힙니다.
    fileprivate func searchChipStyle() -> some View {
        modifier(SearchChipStyle())
    }
}

private struct SearchChipStyle: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.regular)
            // 시스템 `.bordered`는 바탕을 tint의 옅은 색으로 칠하므로 글자색을 주면 회색 바탕이 됩니다.
            .tint(theme.colors.text)
            .manyakMinimumTouchTarget()
    }
}

/// 최근 검색어 칩입니다. 캡슐을 누르면 다시 검색하고 캡슐 안 오른쪽 x로 그 검색어만 지웁니다.
private struct RecentSearchChip: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let term: String
    let onSubmit: () -> Void
    let onRemove: () -> Void

    var body: some View {
        let iconSide = theme.typography.bodyMedium.scaled(theme.sizes.chipCloseIcon, for: dynamicTypeSize)
        // x 버튼은 캡슐 오른쪽 끝부터 이 폭을 차지하고 아이콘을 가운데에 둡니다. 글자 큰 설정에서 아이콘과 함께 넓어집니다.
        let removeWidth = max(theme.sizes.minimumTouchTarget, iconSide + theme.spacing.controlHorizontal * 2)
        Button(action: onSubmit) {
            SearchChipLabel(text: term, maxWidth: theme.sizes.recentSearchChipTextMaxWidth)
                // 시스템 캡슐은 글자 오른쪽에 약 12pt 안쪽 여백을 두므로 그만큼 빼고 x 버튼 자리를 비웁니다.
                .padding(.trailing, removeWidth - theme.spacing.component)
        }
        .searchChipStyle()
        .overlay(alignment: .trailing) {
            Button(action: onRemove) {
                Image(ManyakIcon.close)
                    .resizable()
                    .frame(width: iconSide, height: iconSide)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(width: removeWidth)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .manyakMinimumTouchTarget()
            .accessibilityLabel(HomeText.searchRecentRemove(term))
        }
    }
}
