import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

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
    @State private var showsClose = false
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
            // 가립니다. 뒤로 버튼과 같은 줄에 검색창을 두고 그 오른쪽에 따로 떨어진 닫기 버튼을 들입니다.
            .toolbar {
                ToolbarItem(placement: .title) {
                    StorySearchField(
                        input: $input,
                        isEditing: $isInputFocused,
                        // 막대는 오른쪽 버튼이 들고 나도 가운데 항목의 너비를 다시 묻지 않으므로, 닫기 버튼과 함께 원하는 너비를
                        // 바꿔 다시 재게 합니다. 두 값 모두 남은 자리보다 커서 실제 너비는 남은 자리입니다.
                        idealWidth: showsClose ? screenWidth : screenWidth + 1,
                        onSubmit: submitInput
                    )
                    .onAppear(perform: focusOnFirstOpen)
                }
                if showsClose {
                    ToolbarItem(placement: .topBarTrailing) {
                        // 검색창 밖의 따로 떨어진 버튼입니다. 시스템 검색창의 취소처럼 글자를 비우고 키보드를 내립니다.
                        if input.isEmpty {
                            Button(role: .close, action: cancelInput)
                                .tint(theme.colors.text)
                        } else {
                            Button(role: .close, action: cancelInput)
                                .tint(theme.colors.text)
                                .accessibilityLabel(HomeText.searchClear)
                        }
                    }
                }
            }
            // 입력하는 동안만 닫기를 둡니다. 들고 날 때 다른 막대 버튼처럼 변형하고 검색창이 그 자리까지 늘고 줄어듭니다.
            .onChange(of: isInputFocused, initial: true) { _, shows in
                withAnimation(theme.motion.toolbarItemMorph) { showsClose = shows }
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

    private func cancelInput() {
        input = ""
        isInputFocused = false
    }

    private func submitChip(_ term: String) {
        input = term
        isInputFocused = false
        store.send(.submit(term))
    }
}

/// 막대 가운데의 검색창입니다. 높이는 뒤로 버튼과 같은 최소 터치 영역의 유리 캡슐입니다. 지우기는 검색창 밖의 닫기 버튼이 맡습니다.
private struct StorySearchField: View {
    @Environment(\.manyakTheme) private var theme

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
            StorySearchTextField(
                text: $input,
                isEditing: $isEditing,
                style: theme.typography.bodyLarge,
                textColor: theme.colors.text,
                placeholderColor: theme.colors.textDisabled,
                onSubmit: onSubmit
            )
        }
        .padding(.horizontal, theme.spacing.component)
        .frame(idealWidth: idealWidth, maxWidth: .infinity, minHeight: theme.sizes.minimumTouchTarget)
        // 가운데 막대 항목은 시스템 유리 바탕이 없어 글자만 떠 보이므로 뒤로 버튼과 같은 유리를 직접 둡니다.
        .glassEffect(.regular.interactive(), in: theme.shapes.pill)
    }
}

/// 막대 항목 안의 SwiftUI 입력창은 `FocusState`로 초점을 주거나 거두어도 키보드가 따르지 않아 UIKit 입력창을 씁니다.
/// 초점은 `isEditing`과 맞추고, 창에 붙기 전에 초점을 원하면 붙는 순간 줍니다.
private struct StorySearchTextField: UIViewRepresentable {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var text: String
    @Binding var isEditing: Bool
    let style: ManyakTextStyle
    let textColor: Color
    let placeholderColor: Color
    let onSubmit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> FocusingTextField {
        let field = FocusingTextField()
        field.delegate = context.coordinator
        field.returnKeyType = .search
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.accessibilityLabel = HomeText.searchLabel
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: FocusingTextField, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        let metrics = style.metrics(for: dynamicTypeSize)
        if metrics != coordinator.appliedMetrics {
            coordinator.appliedMetrics = metrics
            let font = UIFont(name: style.face.rawValue, size: metrics.size) ?? .systemFont(ofSize: metrics.size)
            field.defaultTextAttributes = [
                .font: font, .foregroundColor: UIColor(textColor), .kern: metrics.tracking,
            ]
            field.attributedPlaceholder = NSAttributedString(
                string: HomeText.searchPlaceholder,
                attributes: [.font: font, .foregroundColor: UIColor(placeholderColor), .kern: metrics.tracking]
            )
        }
        field.tintColor = UIColor(textColor)
        // 입력창이 보낸 값은 조합 중인 글자까지 담아 늘 같으므로, 다르면 바깥(닫기, 칩, 길이 제한)에서 바꾼 값입니다.
        // 입력창이 이미 앞서간 경우(보낸 값이 아직 돌아오는 중)만 두고, 그 밖에는 조합을 끝내고 덮어씁니다.
        coordinator.withoutEcho {
            if field.text != text, !(field.markedTextRange != nil && text == coordinator.lastSent) {
                field.unmarkText()
                field.text = text
                coordinator.lastSent = text
            }
            field.wantsFocus = isEditing
            if isEditing, !field.isFirstResponder {
                field.focusIfAttached()
            } else if !isEditing, field.isFirstResponder {
                field.resignFirstResponder()
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: FocusingTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: uiView.intrinsicContentSize.height)
    }

    final class FocusingTextField: UITextField {
        var wantsFocus = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if wantsFocus { focusIfAttached() }
        }

        /// 화면을 쌓는 중에는 창에 붙은 뒤에 초점을 받으므로 다음 차례로 미룹니다.
        func focusIfAttached() {
            guard window != nil else { return }
            Task { @MainActor [weak self] in
                guard let self, self.wantsFocus, !self.isFirstResponder else { return }
                self.becomeFirstResponder()
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: StorySearchTextField?
        var appliedMetrics: ManyakTextStyle.Metrics?
        /// 입력창이 마지막으로 바인딩에 보낸 글자입니다.
        var lastSent: String?
        /// 갱신 중에 입력창을 바꾸면 그 변화가 다시 상태로 돌아오지 않게 막습니다.
        private var isApplying = false

        func withoutEcho(_ apply: () -> Void) {
            isApplying = true
            apply()
            isApplying = false
        }

        @objc func textChanged(_ field: UITextField) {
            guard !isApplying else { return }
            let value = field.text ?? ""
            lastSent = value
            parent?.text = value
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if parent?.isEditing == false { parent?.isEditing = true }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            guard !isApplying else { return }
            if parent?.isEditing == true { parent?.isEditing = false }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent?.onSubmit()
            return false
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
