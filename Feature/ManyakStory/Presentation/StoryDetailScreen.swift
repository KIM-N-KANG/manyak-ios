import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation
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
    private let onOpenChat: (String) -> Void
    private let onCreatePersona: () -> Void

    /// - Parameters:
    ///   - onEdit: 소유자의 수정하기입니다. 스토리 ID를 받습니다.
    ///   - onDeleted: 삭제 뒤 이 상세와 위 화면을 걷고 제작 탭 루트로 갑니다.
    ///   - onOpenChat: 만든 채팅의 ID를 받아 같은 스택에 채팅방을 쌓습니다.
    ///   - onCreatePersona: 같은 스택에 이 스토리에서 여는 페르소나 생성을 쌓습니다.
    public init(
        store: StoryDetailStore,
        onEdit: @escaping (String) -> Void,
        onDeleted: @escaping () -> Void,
        onOpenChat: @escaping (String) -> Void,
        onCreatePersona: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.onEdit = onEdit
        self.onDeleted = onDeleted
        self.onOpenChat = onOpenChat
        self.onCreatePersona = onCreatePersona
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
                if let detail = state.detail {
                    StoryDetailFooter(metaProgress: metaProgress) {
                        if state.canLike {
                            StoryLikeButton(isLiked: detail.isLiked, isEnabled: !state.isTogglingLike) {
                                store.send(.toggleLike)
                            }
                        }
                        // 이 버튼은 바로 만들지 않고 시트를 엽니다. 진행 표시는 시트 안 버튼에 둡니다.
                        ManyakButton(StoryDetailText.startChat, fillsWidth: true) { store.send(.openStartSheet) }
                            // 채팅방으로 넘어가는 동안에는 시트를 다시 열지 않습니다.
                            .disabled(state.isStartingChat)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }, action: { viewportBottom = $0 })
            .onAppear { store.send(.appeared) }
            .onChange(of: state.detail != nil) { _, hasDetail in
                #if DEBUG
                    // 화면 누르기 도구 없이 시작 시트를 확인하도록 `-storyDetailOpenStartSheet <persona|startSetting|closed>`로 엽니다.
                    if hasDetail, let row = UserDefaults.standard.string(forKey: "storyDetailOpenStartSheet") {
                        store.send(.openStartSheet)
                        if row == "persona" { store.send(.toggleSheetRow(.persona)) }
                        if row == "startSetting" { store.send(.toggleSheetRow(.startSetting)) }
                    }
                #endif
            }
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
            .sheet(
                isPresented: Binding(
                    get: { store.state.isStartSheetPresented },
                    set: { if !$0 { store.send(.closeStartSheet) } }
                ),
                content: { StoryStartSheet(state: store.state) { store.send($0) } }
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
                    case .openChat(let chatId): onOpenChat(chatId)
                    case .openPersonaCreate: onCreatePersona()
                    case .personaLimitReached: toast?.show(StoryDetailText.personaLimitReached, length: .short)
                    case .chatStartFailed: toast?.show(StoryDetailText.startChatFailed, length: .short)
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
                        personas: state.personas,
                        selectedPersona: state.selectedPersona,
                        onSelectPersona: { store.send(.selectPersona($0)) },
                        onCreatePersona: { store.send(.createPersona) },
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
    let personas: [Persona]
    let selectedPersona: Persona?
    let onSelectPersona: (String?) -> Void
    let onCreatePersona: () -> Void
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
                        personas: personas,
                        selectedPersona: selectedPersona,
                        onSelectPersona: onSelectPersona,
                        onCreatePersona: onCreatePersona,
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
