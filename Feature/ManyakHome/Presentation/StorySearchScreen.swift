import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 스토리 검색 화면입니다. 탐색 탭 스택에 쌓이고 내비게이션 바의 시스템 뒤로 버튼 오른쪽에 검색 입력을 둡니다.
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
    /// 화면 폭입니다. 막대 항목은 처음 그린 폭으로 자리를 잡아 화면을 잰 뒤에야 폭을 알면 입력이 사라지므로
    /// 장면의 화면 폭으로 시작합니다.
    @State private var screenWidth = Self.sceneWidth
    @FocusState private var isInputFocused: Bool
    private let onOpenStory: (String) -> Void

    /// 가운데 입력이 양쪽에 비워 둘 폭입니다. 왼쪽의 시스템 뒤로 버튼(막대 여백, 버튼)과 같은 폭을 오른쪽에도 둡니다.
    static func backButtonReservedWidth(_ theme: ManyakTheme) -> CGFloat {
        (theme.spacing.gutter + theme.sizes.minimumTouchTarget) * 2
    }

    private static var sceneWidth: CGFloat {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.screen.bounds.width }.first ?? 0
    }

    public init(store: StorySearchStore, onOpenStory: @escaping (String) -> Void) {
        _store = State(wrappedValue: store)
        self.onOpenStory = onOpenStory
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .navigationBarTitleDisplayMode(.inline)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { if $0 > 0 { screenWidth = $0 } }
            .toolbar {
                // 가운데 자리는 내용 폭만 받고 넓으면 넘침 메뉴로 밀리므로 뒤로 버튼과 겹치지 않는 폭을 직접 줍니다.
                ToolbarItem(placement: .principal) {
                    searchField
                        .frame(width: max(0, screenWidth - Self.backButtonReservedWidth(theme)))
                }
            }
            .onAppear {
                store.send(.appeared)
                // 처음 열 때만 입력에 초점을 둡니다. 상세에서 돌아오면 키보드를 다시 올리지 않습니다.
                if !hasFocusedOnOpen {
                    hasFocusedOnOpen = true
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
            Text(HomeText.searchEmpty)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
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

    private var searchField: some View {
        HStack(spacing: theme.spacing.compact) {
            Image(ManyakIcon.search)
                .resizable()
                .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                .foregroundStyle(theme.colors.textSubtle)
            TextField(text: $input, prompt: Text(HomeText.searchPlaceholder).foregroundStyle(theme.colors.textSubtlest))
            {
                Text(HomeText.searchLabel)
            }
            .manyakTextStyle(theme.typography.bodyMedium)
            .foregroundStyle(theme.colors.text)
            .focused($isInputFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(submitInput)
            .onChange(of: input) { _, value in
                input = Self.clamped(value)
            }
            if !input.isEmpty {
                Button(action: clear) {
                    Image(ManyakIcon.close)
                        .resizable()
                        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                        .foregroundStyle(theme.colors.textSubtlest)
                        .frame(minWidth: theme.sizes.minimumTouchTarget, minHeight: theme.sizes.input)
                        .expandingHitArea(to: theme.sizes.minimumTouchTarget)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(HomeText.searchClear)
            }
        }
        .padding(.leading, theme.spacing.controlHorizontal)
        .padding(.trailing, input.isEmpty ? theme.spacing.controlHorizontal : 0)
        .frame(maxWidth: .infinity, minHeight: theme.sizes.input)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(theme.colors.borderInput, lineWidth: theme.sizes.inputBorderWidth)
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

    /// 검색 전 화면으로 돌아가고 입력에 초점을 둡니다.
    private func clear() {
        input = ""
        store.send(.clear)
        isInputFocused = true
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
                                .expandingHitArea(to: theme.sizes.minimumTouchTarget)
                        }
                        .buttonStyle(.plain)
                    }
                    ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.compact) {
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
                    ManyakFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: theme.spacing.compact) {
                        ForEach(featuredGenres, id: \.self) { genre in
                            Button {
                                onSubmit(genre)
                            } label: {
                                Text(genre)
                                    .manyakTextStyle(theme.typography.bodyMedium)
                                    .foregroundStyle(theme.colors.text)
                                    .lineLimit(1)
                                    .padding(.horizontal, theme.spacing.controlHorizontal)
                                    .frame(minHeight: theme.sizes.input)
                                    .background(theme.colors.backgroundNeutral, in: theme.shapes.pill)
                                    .expandingHitArea(to: theme.sizes.minimumTouchTarget)
                            }
                            .buttonStyle(.manyakPressedOverlay(theme.shapes.pill))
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

/// 최근 검색어 칩입니다. 글자를 누르면 다시 검색하고 오른쪽 x로 그 검색어만 지웁니다.
private struct RecentSearchChip: View {
    @Environment(\.manyakTheme) private var theme

    let term: String
    let onSubmit: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSubmit) {
                Text(term)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.text)
                    .lineLimit(1)
                    .frame(maxWidth: theme.sizes.recentSearchChipTextMaxWidth, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, theme.spacing.controlHorizontal)
                    .frame(minHeight: theme.sizes.input)
                    .expandingHitArea(to: theme.sizes.minimumTouchTarget)
            }
            .buttonStyle(.plain)
            Button(action: onRemove) {
                Image(ManyakIcon.close)
                    .resizable()
                    .frame(width: theme.sizes.chipCloseIcon, height: theme.sizes.chipCloseIcon)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(width: theme.sizes.minimumTouchTarget, height: theme.sizes.input)
                    .expandingHitArea(to: theme.sizes.minimumTouchTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(HomeText.searchRecentRemove(term))
        }
        .background(theme.colors.backgroundNeutral, in: theme.shapes.pill)
    }
}

extension View {
    /// 보이는 높이는 그대로 두고 누르는 영역만 위아래로 `height`까지 넓힙니다. 칩 사이 간격(8pt)보다 적게 넓혀 이웃과 겹치지 않습니다.
    fileprivate func expandingHitArea(to height: CGFloat) -> some View {
        modifier(ExpandingHitArea(height: height))
    }
}

private struct ExpandingHitArea: ViewModifier {
    let height: CGFloat
    @State private var visibleHeight: CGFloat = 0

    func body(content: Content) -> some View {
        let extra = max(0, (height - visibleHeight) / 2)
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
            .padding(.vertical, extra)
            .contentShape(.rect)
            .padding(.vertical, -extra)
    }
}
