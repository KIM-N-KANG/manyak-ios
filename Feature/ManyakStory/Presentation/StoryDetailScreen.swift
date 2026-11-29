import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 스토리 상세입니다. 표지와 제목, 소개와 장르, 엔딩 이력, 주요 내용, 시작 상황, 주변 인물, 작성자와 제작일을 보입니다.
///
/// 헤더는 시스템 내비게이션 바를 두고 히어로를 지나는 동안 바탕만 투명에서 surface로 바꿉니다. 표지가 있으면 그동안
/// 막대 버튼을 그림 위 색으로 둡니다. 본문 제목이 막대 뒤로 가려지면 같은 제목을 막대에 보입니다.
public struct StoryDetailScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: StoryDetailStore
    /// 본문의 세로 스크롤 위치입니다.
    @State private var scrollOffset: CGFloat = 0
    /// 본문 제목 아래 끝의 스크롤 내용 좌표입니다.
    @State private var titleBottom: CGFloat = .infinity
    @State private var heroHeight: CGFloat = 0
    /// 상태 바와 내비게이션 바를 합친 높이입니다.
    @State private var barHeight: CGFloat = 0
    /// 표지 그림을 받지 못한 주소입니다. 받지 못한 표지는 뷰어로 열지 않고 막대 버튼도 밝히지 않습니다.
    @State private var failedCoverURL: URL?

    /// 메타 블록 위 끝의 화면 좌표입니다. 하단 바 바탕을 메타 색으로 바꾸는 데 씁니다.
    @State private var metaTop: CGFloat = .infinity
    /// 화면 아래 끝의 전역 좌표입니다. 메타 위 끝과 같은 좌표계로 잽니다.
    @State private var viewportBottom: CGFloat = 0
    private let onEdit: (String) -> Void
    private let onDeleted: () -> Void

    /// - Parameters:
    ///   - onEdit: 소유자의 수정하기입니다. 스토리 ID를 받습니다.
    ///   - onDeleted: 삭제 뒤 이 상세와 위 화면을 걷고 제작 탭 루트로 갑니다.
    public init(store: StoryDetailStore, onEdit: @escaping (String) -> Void, onDeleted: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onEdit = onEdit
        self.onDeleted = onDeleted
    }

    public var body: some View {
        let state = store.state
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { barHeight = $0 }
            .overlay(alignment: .top) {
                // 막대 바탕입니다. 시스템 막대 바탕은 숨기고 스크롤 진행률로 surface를 덮습니다.
                theme.colors.surface
                    .opacity(headerProgress(state))
                    .frame(height: barHeight)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbarColorScheme(isOverCover(state) ? .dark : nil, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(state.detail?.title ?? "")
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(1)
                        .opacity(showsBarTitle(state) ? 1 : 0)
                        .animation(
                            .easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000),
                            value: showsBarTitle(state)
                        )
                        .accessibilityHidden(!showsBarTitle(state))
                }
            }
            .toolbar {
                if state.detail != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.send(.openOptions)
                        } label: {
                            Image(ManyakIcon.moreHorizontal)
                                .resizable()
                                .frame(width: theme.sizes.tabIcon, height: theme.sizes.tabIcon)
                        }
                        .accessibilityLabel(StoryDetailText.options)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let detail = state.detail, state.canLike {
                    StoryDetailFooter(metaProgress: metaProgress) {
                        StoryLikeButton(isLiked: detail.isLiked, isEnabled: !state.isTogglingLike) {
                            store.send(.toggleLike)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }, action: { viewportBottom = $0 })
            .onAppear { store.send(.appeared) }
            .manyakImageViewer(url: state.imageViewerURL) { store.send(.closeImageViewer) }
            .sheet(
                isPresented: Binding(
                    get: { store.state.isOptionsPresented },
                    set: { if !$0 { store.send(.dismissOptions) } }
                ),
                onDismiss: { store.send(.optionsDismissed) },
                content: {
                    if let detail = state.detail {
                        StoryDetailOptionsSheet(detail: detail) { store.send(.chooseOption($0)) }
                            .manyakSheetContent()
                    }
                }
            )
            .manyakConfirmationAlert(
                StoryDetailText.deleteTitle,
                isPresented: Binding(
                    get: { store.state.isDeleteConfirmPresented && !store.state.isDeleting },
                    set: { if !$0 { store.send(.cancelDelete) } }
                ),
                message: StoryDetailText.deleteDescription,
                cancelLabel: StoryDetailText.deleteCancel,
                confirmLabel: StoryDetailText.delete,
                isDestructive: true,
                onConfirm: { store.send(.confirmDelete) }
            )
            .storyReportSheet(state.report) { store.send(.report($0)) }
            .manyakOnExternalEntry { store.send(.dismissForExternalEntry) }
            // 삭제 요청 중에 떠나면 성공해도 제작 탭으로 가지 못하므로 뒤로 조작을 막고 진행을 보입니다.
            .navigationBarBackButtonHidden(state.isDeleting)
            .manyakBlocksInteractivePop(state.isDeleting)
            .overlay {
                if state.isDeleting {
                    ManyakProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.colors.surface.opacity(0.6))
                        .accessibilityLabel(StoryDetailText.deleting)
                }
            }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .likeFailed: toast?.show(StoryDetailText.likeFailed, length: .short)
                    case .openEdit(let storyId): onEdit(storyId)
                    case .deleted:
                        toast?.show(StoryDetailText.deleted, length: .short)
                        onDeleted()
                    case .deleteFailed: toast?.show(StoryDetailText.deleteFailed, length: .short)
                    }
                }
            }
    }

    /// 메타 블록이 아래에서 올라오는 정도입니다. 하단 바 바탕을 surface에서 메타 색으로 바꿉니다.
    /// 메타 블록이 없으면 늘 0입니다.
    private var metaProgress: Double {
        guard metaTop.isFinite, viewportBottom > 0 else { return 0 }
        let distance = viewportBottom - metaTop
        let linear = min(1, max(0, distance / max(1, theme.sizes.control * 2)))
        // 가장자리에서 천천히 바뀌는 smoothstep입니다. Android와 같은 곡선입니다.
        return linear * linear * (3 - 2 * linear)
    }

    @ViewBuilder
    private func content(_ state: StoryDetailState) -> some View {
        switch state.content {
        case .loading:
            if state.isLoading { StoryDetailSkeleton() }
        case .notFound:
            Text(StoryDetailText.notFound)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, theme.spacing.gutter)
        case .failed:
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
        case .detail:
            if let detail = state.detail {
                ScrollView {
                    StoryDetailBody(
                        detail: detail,
                        selectedStartSetting: state.selectedStartSetting,
                        coverFailed: detail.coverURL != nil && detail.coverURL == failedCoverURL,
                        onCoverFailed: { failedCoverURL = detail.coverURL },
                        onOpenThumbnail: { store.send(.openThumbnail) },
                        onOpenImage: { store.send(.openImage($0)) },
                        onSelectStartSetting: { store.send(.selectStartSetting(id: $0)) },
                        onHeroHeight: { heroHeight = $0 },
                        onTitleBottom: { titleBottom = $0 },
                        onMetaTop: { metaTop = $0 }
                    )
                }
                .ignoresSafeArea(edges: .top)
                .defaultScrollAnchor(Self.debugInitialAnchor)
                // 막대 바탕은 진행률로 직접 덮으므로 시스템의 위쪽 흐림을 끕니다. 켜 두면 표지 위가 뿌옇게 가려집니다.
                .scrollEdgeEffectHidden(true, for: .top)
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: {
                    scrollOffset = $1
                }
            }
        }
    }

    /// 화면 누르기 도구 없이 아래 구획을 확인하도록 Debug 빌드에서만 `-storyDetailScrollTo <0...1>`로 처음 스크롤 위치를 정합니다.
    private static var debugInitialAnchor: UnitPoint? {
        #if DEBUG
            let ratio = UserDefaults.standard.double(forKey: "storyDetailScrollTo")
            return ratio > 0 ? UnitPoint(x: 0, y: ratio) : nil
        #else
            return nil
        #endif
    }

    /// 히어로를 지나는 동안 0에서 1로 오릅니다. 본문이 없으면 처음부터 1입니다.
    private func headerProgress(_ state: StoryDetailState) -> Double {
        guard state.detail != nil else { return 1 }
        let distance = heroHeight - barHeight
        guard distance > 0 else { return 1 }
        return min(1, max(0, scrollOffset / distance))
    }

    /// 표지 위에 막대가 걸쳐 있는 동안 막대 버튼을 밝게 둡니다.
    private func isOverCover(_ state: StoryDetailState) -> Bool {
        guard let url = state.detail?.coverURL, url != failedCoverURL else { return false }
        return headerProgress(state) < 0.5
    }

    /// 본문 제목 아래 끝이 막대 아래 끝까지 올라가 가려지면 막대에 같은 제목을 보입니다.
    /// `titleBottom`은 스크롤 뷰의 보이는 영역 기준이라 스크롤한 만큼 이미 줄어 있습니다.
    private func showsBarTitle(_ state: StoryDetailState) -> Bool {
        state.detail != nil && titleBottom <= barHeight
    }
}

/// 상세 본문입니다. 값이 없는 구획은 자리를 비우지 않고 그리지 않습니다.
private struct StoryDetailBody: View {
    @Environment(\.manyakTheme) private var theme

    let detail: StoryDetail
    let selectedStartSetting: StoryDetail.StartSetting?
    let coverFailed: Bool
    let onCoverFailed: () -> Void
    let onOpenThumbnail: () -> Void
    let onOpenImage: (URL) -> Void
    let onSelectStartSetting: (String) -> Void
    let onHeroHeight: (CGFloat) -> Void
    let onTitleBottom: (CGFloat) -> Void
    let onMetaTop: (CGFloat) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoryDetailHero(detail: detail, coverFailed: coverFailed, onFailure: onCoverFailed, onOpen: onOpenThumbnail)
                .onGeometryChange(for: CGFloat.self, of: \.size.height, action: onHeroHeight)
            titleBlock
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.gutter)
            if let description = detail.description {
                section(StoryDetailText.description) {
                    Text(description)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.text)
                }
            }
            if let selectedStartSetting {
                section(StoryDetailText.startSettings) {
                    StartSettingSection(
                        settings: detail.startSettings,
                        selected: selectedStartSetting,
                        onSelect: onSelectStartSetting,
                        onOpenImage: onOpenImage
                    )
                }
            }
            if !detail.characters.isEmpty {
                VStack(alignment: .leading, spacing: theme.spacing.gutter) {
                    sectionTitle(StoryDetailText.characters)
                        .padding(.horizontal, theme.spacing.gutter)
                    StoryCharacterSection(characters: detail.characters, onOpenImage: onOpenImage)
                }
                .padding(.top, theme.spacing.block)
            }
            if StoryDetailMeta.hasRows(detail) {
                StoryDetailMeta(detail: detail)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }, action: onMetaTop)
                    .padding(.top, theme.spacing.gutter)
            }
        }
        .padding(.bottom, theme.spacing.screenBottom)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                Text(detail.title)
                    .manyakTextStyle(theme.typography.headlineSmall)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .scrollView).maxY }, action: onTitleBottom)
                if !detail.oneLineIntro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(detail.oneLineIntro)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.textSubtle)
                }
            }
            badgeRow(detail.genres)
            badgeRow(detail.reachedEndings)
        }
    }

    @ViewBuilder
    private func badgeRow(_ names: [String]) -> some View {
        if !names.isEmpty {
            ManyakFlowLayout(horizontalSpacing: theme.spacing.inline, verticalSpacing: theme.spacing.inline) {
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    ManyakGenreBadge(name, scale: .large)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            sectionTitle(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.block)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .manyakTextStyle(theme.typography.titleMediumStrong)
            .foregroundStyle(theme.colors.text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 화면 폭 전체의 각진 3:4 표지와 아래 구분선입니다. 오른쪽 아래에 좋아요 수와 턴 수를 둡니다.
private struct StoryDetailHero: View {
    @Environment(\.manyakTheme) private var theme

    let detail: StoryDetail
    let coverFailed: Bool
    let onFailure: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    if let url = detail.coverURL, !coverFailed {
                        Button(action: onOpen) {
                            ManyakRemoteImage(url: url, onFailure: onFailure)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(StoryDetailText.thumbnailOpen)
                    } else {
                        ManyakStoryCoverPlaceholder()
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: theme.spacing.inline) {
                        ManyakCoverCountBadge(.likes, count: detail.likeCount, scale: .large)
                        ManyakCoverCountBadge(.turns, count: detail.turnCount, scale: .large)
                    }
                    .padding(theme.spacing.component)
                }
                .clipped()
            theme.colors.border
                .frame(height: theme.sizes.borderWidth)
        }
    }
}

/// 제작자, 생성일과 소유자에게만 보이는 공개 범위입니다. 하나도 없으면 그리지 않습니다.
private struct StoryDetailMeta: View {
    @Environment(\.manyakTheme) private var theme

    let detail: StoryDetail

    var body: some View {
        let rows = self.rows
        if !rows.isEmpty {
            VStack(spacing: theme.spacing.gutter) {
                ForEach(rows, id: \.label) { row in
                    HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gutter) {
                        Text(row.label)
                            .manyakTextStyle(theme.typography.labelLarge)
                        Spacer(minLength: 0)
                        Text(row.value)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .multilineTextAlignment(.trailing)
                    }
                    .foregroundStyle(theme.colors.textSubtle)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(theme.spacing.gutter)
            .frame(maxWidth: .infinity)
            .background(theme.colors.backgroundNeutral)
        }
    }

    static func hasRows(_ detail: StoryDetail) -> Bool {
        detail.authorNickname != nil || detail.createdDate != nil || (detail.isOwner && detail.visibility != nil)
    }

    private var rows: [(label: String, value: String)] {
        var rows: [(label: String, value: String)] = []
        if let author = detail.authorNickname { rows.append((StoryDetailText.author, author)) }
        if let date = detail.createdDate { rows.append((StoryDetailText.createdAt, date)) }
        if detail.isOwner, let visibility = detail.visibility {
            rows.append(
                (
                    StoryDetailText.visibility,
                    visibility == .public ? StoryDetailText.visibilityPublic : StoryDetailText.visibilityPrivate
                )
            )
        }
        return rows
    }
}

/// 첫 조회의 골격입니다. 본문과 같은 순서로 표지, 제목, 소개, 장르와 구획 하나를 둡니다.
private struct StoryDetailSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                ManyakSkeletonBlock(shape: Rectangle())
                    .aspectRatio(3 / 4, contentMode: .fit)
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    bar(widthRatio: 0.6, height: theme.sizes.skeletonTitleBar)
                    bar(widthRatio: 0.9, height: theme.sizes.skeletonLineBar)
                    HStack(spacing: theme.spacing.inline) {
                        ForEach(0..<3, id: \.self) { _ in
                            ManyakSkeletonBlock()
                                .frame(width: theme.sizes.skeletonGenreBarWidth, height: theme.sizes.storyBadgeLarge)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
    }

    private func bar(widthRatio: CGFloat, height: CGFloat) -> some View {
        GeometryReader { proxy in
            ManyakSkeletonBlock().frame(width: proxy.size.width * widthRatio, height: height)
        }
        .frame(height: height)
    }
}

#if DEBUG
    private struct PreviewStoryDetails: StoryDetailSource {
        func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail> {
            .success(
                StoryDetail(
                    id: id,
                    title: "미리보기 스토리",
                    oneLineIntro: "한 줄 소개입니다",
                    authorNickname: "마냑",
                    description: "주요 내용입니다",
                    genres: ["판타지", "로맨스"],
                    thumbnailURL: nil,
                    likeCount: 1_234,
                    isLiked: false,
                    turnCount: 56,
                    createdDate: "2026-11-30",
                    startSettings: [
                        StoryDetail.StartSetting(id: "a", name: "첫 상황", startSituation: "상황 설명", endings: ["엔딩"])
                    ],
                    reachedEndings: ["엔딩"],
                    characters: [StoryDetail.Character(name: "서린", imageURL: nil, description: "인물 소개")],
                    isOwner: true,
                    visibility: .private
                )
            )
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking, CrashReporting {
        func track(_ event: AnalyticsEvent) {}
        func setCrashKeys(_ keys: CrashKeys) {}
        func recordNonFatal(_ error: DomainError) {}
    }

    private struct PreviewActions: StoryLiking, StoryDeletion, StoryReporting {
        func setLiked(_ liked: Bool, storyId: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }
    }

    #Preview {
        NavigationStack {
            StoryDetailScreen(
                store: StoryDetailStore(
                    storyId: "preview",
                    details: PreviewStoryDetails(),
                    likes: PreviewActions(),
                    deletion: PreviewActions(),
                    reports: StoryReportSubmitter(
                        reports: PreviewActions(),
                        analytics: PreviewAnalytics(),
                        crashes: PreviewAnalytics(),
                        showToast: { _ in }
                    ),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock()
                ),
                onEdit: { _ in },
                onDeleted: {}
            )
        }
        .manyakTheme()
    }
#endif
