import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 스토리 검색 화면입니다. 탐색 탭 스택에 쌓이고 검색창은 뒤로 버튼과 같은 막대 줄에 있습니다.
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
    @State private var screenWidth: CGFloat = 0
    /// 검색창에 초점이 있는지입니다. 검색창은 막대 안이라 초점 상태를 검색창이 갖고 이 값과 맞춥니다.
    @State private var isInputFocused = false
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
            // 시스템 검색창(`searchable`)은 iPhone에서 뒤로 버튼 아래 칸으로 내려가고 누르면 막대 자리로 올라가며 뒤로 버튼을
            // 가립니다. 뒤로 버튼과 같은 줄에 검색창을 두고 초점이 가면 오른쪽에 닫기 버튼을 들입니다.
            .toolbar {
                ToolbarItem(placement: .title) {
                    StorySearchField(
                        input: $input,
                        isEditing: $isInputFocused,
                        idealWidth: screenWidth,
                        onSubmit: submitInput
                    )
                    .onAppear(perform: focusOnFirstOpen)
                }
                if isInputFocused {
                    ToolbarItem(placement: .topBarTrailing) {
                        // 라벨과 접근성 이름은 시스템이 줍니다. 시스템 검색창의 닫기처럼 글자를 비우고 키보드를 내립니다.
                        Button(role: .close) {
                            input = ""
                            withAnimation(theme.motion.expand) { isInputFocused = false }
                        }
                        .tint(theme.colors.text)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { screenWidth = $0 }
            .onChange(of: input) { _, value in
                let clamped = Self.clamped(value)
                if clamped != value { input = clamped }
                // 지우기와 닫기는 글자를 비우므로 검색 전 화면으로 돌아갑니다. 제출이 아직 처리되기 전일 수 있어
                // 검색어 유무를 보지 않고 보냅니다.
                if clamped.isEmpty { store.send(.clear) }
            }
            .onAppear {
                store.send(.appeared)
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

    /// 처음 열 때만 입력에 초점을 둡니다. 상세에서 돌아오면 키보드를 다시 올리지 않습니다.
    private func focusOnFirstOpen() {
        guard !hasFocusedOnOpen else { return }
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

    private func submitInput() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // 짧으면 입력을 그대로 두고 Store가 길이를 안내합니다.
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

/// 막대 가운데의 검색창입니다. 높이는 뒤로 버튼과 같은 최소 터치 영역의 유리 캡슐이고 글자가 있으면 끝에 지우기 버튼을 둡니다.
private struct StorySearchField: View {
    @Environment(\.manyakTheme) private var theme

    // 막대 항목은 화면과 다른 호스트에 그려져 화면의 초점 상태가 닿지 않으므로 초점 상태를 여기에 둡니다.
    @FocusState private var isFocused: Bool
    @Binding var input: String
    @Binding var isEditing: Bool
    /// 막대는 항목에 너비를 제안하지 않고 원하는 너비를 받은 뒤 남은 자리로 줄입니다. 화면 너비를 원하게 해 남은 자리를 채웁니다.
    let idealWidth: CGFloat
    let onSubmit: () -> Void

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Image(ManyakIcon.search)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .accessibilityHidden(true)
            TextField(text: $input, prompt: Text(HomeText.searchPlaceholder)) {
                Text(HomeText.searchLabel)
            }
            .manyakTextStyle(theme.typography.bodyLarge)
            .foregroundStyle(theme.colors.text)
            .focused($isFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(onSubmit)
            if !input.isEmpty {
                Button {
                    input = ""
                } label: {
                    Image(ManyakIcon.close)
                        .resizable()
                        .renderingMode(.template)
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.textSubtle)
                }
                .buttonStyle(.borderless)
                .manyakMinimumTouchTarget()
                .accessibilityLabel(HomeText.searchClear)
            }
        }
        .padding(.horizontal, theme.spacing.component)
        .frame(idealWidth: idealWidth, maxWidth: .infinity, minHeight: theme.sizes.minimumTouchTarget)
        // 가운데 막대 항목은 시스템 유리 바탕이 없어 글자만 떠 보이므로 뒤로 버튼과 같은 유리를 직접 둡니다.
        .glassEffect(.regular.interactive(), in: theme.shapes.pill)
        .onChange(of: isFocused) { _, focused in
            // 막대의 닫기 버튼이 들고 나는 것만 움직입니다. 제출과 함께 바뀌는 본문 전환은 움직이지 않습니다.
            if isEditing != focused { withAnimation(theme.motion.expand) { isEditing = focused } }
        }
        .onChange(of: isEditing, initial: true) { _, editing in
            if isFocused != editing { isFocused = editing }
        }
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
                            .buttonStyle(.manyakChip)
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

/// 칩 글자입니다. 캡슐 바탕, 테두리, 높이와 눌림은 공용 칩 스타일이 줍니다.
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
                // 칩은 글자 오른쪽에 controlHorizontal 안쪽 여백을 두므로 그만큼 빼고 x 버튼 자리를 비웁니다.
                .padding(.trailing, removeWidth - theme.spacing.controlHorizontal)
        }
        .buttonStyle(.manyakChip)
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
