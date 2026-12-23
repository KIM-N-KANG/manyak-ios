import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation
import SwiftUI

/// 스토리 상세입니다. 표지와 제목, 소개와 장르, 엔딩 이력, 주요 내용, 시작 상황, 주변 인물, 작성자와 제작일을 보입니다.
///
/// 헤더는 시스템 내비게이션 바입니다. 표지는 막대 아래까지 채우고 막대 버튼은 시스템 유리 바탕으로 읽히게 합니다.
/// 표지가 막대 뒤에 있는 동안에는 위쪽 가장자리 효과를 끄고, 표지 아래 본문이 막대 밑으로 들어오면 켭니다.
/// 본문 제목이 막대 뒤로 가려지면 같은 제목을 막대 제목으로 보입니다.
public struct StoryDetailScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: StoryDetailStore
    /// 본문 제목 아래 끝의 스크롤 내용 좌표입니다.
    @State private var titleBottom: CGFloat = .infinity
    /// 표지 아래 끝이 막대 아래 끝보다 위로 올라갔는지입니다. 그 전에는 표지가 흐려지지 않게 위쪽 가장자리 효과를 끕니다.
    @State private var isHeroPastBar = false
    /// 상태 바와 내비게이션 바를 합친 높이입니다.
    @State private var barHeight: CGFloat = 0
    /// 표지 그림을 받지 못한 주소입니다. 받지 못한 표지는 뷰어로 열지 않습니다.
    @State private var failedCoverURL: URL?
    @State private var isOptionsPresented = false
    /// 시작 시트가 화면에 있습니다. 닫히는 동안에도 참이고 다 내려간 뒤 거짓이 됩니다.
    @State private var isStartSheetOnScreen = false
    /// 시작 시트가 다 내려간 뒤 쌓을 채팅방입니다. 시트가 내려가는 동안 채팅방을 쌓으면 두 전환이 겹칩니다.
    @State private var pendingChatId: String?
    private let onEdit: (String) -> Void
    private let onDeleted: () -> Void
    private let onAuthorBlocked: () -> Void
    private let onOpenChat: (String) -> Void
    private let onCreatePersona: () -> Void
    private let onLoginRequired: (_ onSignedIn: @escaping @MainActor () -> Void) -> Void

    /// - Parameters:
    ///   - onEdit: 소유자의 수정하기입니다. 스토리 ID를 받습니다.
    ///   - onDeleted: 삭제 뒤 이 상세와 위 화면을 걷고 제작 탭 루트로 갑니다.
    ///   - onAuthorBlocked: 작성자를 차단한 뒤 앞 화면으로 돌아갑니다.
    ///   - onOpenChat: 만든 채팅의 ID를 받아 같은 스택에 채팅방을 쌓습니다.
    ///   - onCreatePersona: 같은 스택에 이 스토리에서 여는 페르소나 생성을 쌓습니다.
    ///   - onLoginRequired: 로그인 화면을 띄웁니다. 로그인과 동의를 마쳤을 때만 받은 일을 실행합니다.
    public init(
        store: StoryDetailStore,
        onEdit: @escaping (String) -> Void,
        onDeleted: @escaping () -> Void,
        onAuthorBlocked: @escaping () -> Void,
        onOpenChat: @escaping (String) -> Void,
        onCreatePersona: @escaping () -> Void,
        onLoginRequired: @escaping (_ onSignedIn: @escaping @MainActor () -> Void) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.onEdit = onEdit
        self.onDeleted = onDeleted
        self.onAuthorBlocked = onAuthorBlocked
        self.onOpenChat = onOpenChat
        self.onCreatePersona = onCreatePersona
        self.onLoginRequired = onLoginRequired
    }

    public var body: some View {
        let state = store.state
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { barHeight = $0 }
            // 제목이 본문에 보이는 동안에는 막대 제목을 비워 같은 제목을 두 번 보이지 않습니다.
            .navigationTitle(showsBarTitle(state) ? state.detail?.title ?? "" : "")
            .navigationBarTitleDisplayMode(.inline)
            // 더보기는 상세를 읽기 전에도 두어 화면이 쌓일 때 막대가 뒤로 버튼과 함께 변형하며 들입니다. 상세가 오면 켭니다.
            // 차단한 작성자의 스토리에는 할 수 있는 관리 동작이 없어 두지 않습니다.
            .toolbar {
                if state.content != .authorBlocked {
                    ToolbarItem(placement: .topBarTrailing) {
                        ManyakToolbarButton(.moreHorizontal, accessibilityName: StoryDetailText.options) {
                            isOptionsPresented = true
                        }
                        .disabled(state.detail == nil || state.isLeaving)
                    }
                }
            }
            // 고른 항목은 시트가 다 닫힌 뒤 처리하므로 신고 시트나 삭제 확인과 겹치지 않습니다.
            .manyakOptionsSheet(
                isPresented: $isOptionsPresented,
                kind: state.detail?.isOwner == true ? StoryDetailText.kindMine : StoryDetailText.kindStory,
                title: state.detail?.title ?? "",
                options: StoryDetailOptions.options(for: state.detail),
                onChoose: { store.send(.chooseOption($0)) }
            )
            // 좋아요와 시작 버튼은 막대 바탕 없이 본문 위에 뜬 유리 버튼입니다.
            .manyakBottomBar(isPresented: state.detail != nil) {
                if let detail = state.detail {
                    HStack(spacing: theme.spacing.component) {
                        if state.canLike {
                            StoryLikeButton(isLiked: detail.isLiked, isEnabled: !state.isTogglingLike) {
                                store.send(.toggleLike)
                            }
                        }
                        // 이 버튼은 바로 만들지 않고 시트를 엽니다. 진행 표시는 시트 안 버튼에 둡니다.
                        ManyakButton(StoryDetailText.startChat, fillsWidth: true, controlSize: .extraLarge) {
                            store.send(.openStartSheet)
                        }
                        // 채팅방으로 넘어가는 동안에는 시트를 다시 열지 않습니다.
                        .disabled(state.isStartingChat)
                    }
                }
            }
            .onAppear { store.send(.appeared) }
            .onChange(of: state.detail != nil) { _, hasDetail in
                // 다시 읽다가 차단된 스토리로 바뀌면 고를 수 있는 항목이 없으므로 열린 옵션 시트도 닫습니다.
                if !hasDetail { isOptionsPresented = false }
                #if DEBUG
                    // 화면 누르기 도구 없이 시작 시트를 확인하도록 `-storyDetailOpenStartSheet <persona|startSetting|closed>`로 엽니다.
                    // `-storyDetailOpenOptions YES`는 더보기 옵션 시트를 엽니다. 시트는 하나만 뜨므로 옵션 시트가 먼저입니다.
                    if hasDetail, UserDefaults.standard.bool(forKey: "storyDetailOpenOptions") {
                        isOptionsPresented = true
                    } else if hasDetail, let row = UserDefaults.standard.string(forKey: "storyDetailOpenStartSheet") {
                        store.send(.openStartSheet)
                        if row == "persona" { store.send(.toggleSheetRow(.persona)) }
                        if row == "startSetting" { store.send(.toggleSheetRow(.startSetting)) }
                        // `-storyDetailStartChat YES`는 시트가 올라온 뒤 시작 버튼을 누릅니다.
                        if UserDefaults.standard.bool(forKey: "storyDetailStartChat") {
                            Task {
                                try? await Task.sleep(for: .seconds(1))
                                store.send(.startChat)
                            }
                        }
                    }
                #endif
            }
            .manyakImageViewer(url: state.imageViewerURL) { store.send(.closeImageViewer) }
            .sheet(
                isPresented: Binding(
                    get: { store.state.isStartSheetPresented },
                    set: { if !$0 { store.send(.closeStartSheet) } }
                ),
                onDismiss: {
                    isStartSheetOnScreen = false
                    if let chatId = pendingChatId {
                        pendingChatId = nil
                        onOpenChat(chatId)
                    }
                },
                content: {
                    StoryStartSheet(state: store.state) { store.send($0) }
                        .onAppear { isStartSheetOnScreen = true }
                }
            )
            .manyakConfirmationAlert(
                StoryDetailText.deleteTitle,
                isPresented: Binding(
                    get: { store.state.isDeleteConfirmPresented && !store.state.isDeleting },
                    set: { if !$0 { store.send(.cancelDelete) } }
                ),
                message: StoryDetailText.deleteDescription,
                confirmLabel: StoryDetailText.delete,
                isDestructive: true,
                onConfirm: { store.send(.confirmDelete) }
            )
            .manyakConfirmationAlert(
                StoryDetailText.blockAuthorTitle,
                isPresented: Binding(
                    get: { store.state.isBlockAuthorConfirmPresented && !store.state.isBlockingAuthor },
                    set: { if !$0 { store.send(.cancelBlockAuthor) } }
                ),
                message: StoryDetailText.blockAuthorDescription,
                confirmLabel: StoryDetailText.blockAuthorConfirm,
                isDestructive: true,
                onConfirm: { store.send(.confirmBlockAuthor) }
            )
            // 로그인을 마치고 돌아와 시트를 여는 때가 셸이 가입 결과를 알리는 때와 겹칩니다. 채팅을 만들었으면 채팅방이 다
            // 올라와 자기 안내를 미룰 때까지 놓지 않습니다.
            .manyakHoldsShellNotices(state.isStartSheetPresented || isStartSheetOnScreen || state.isStartingChat)
            .storyReportSheet(state.report) { store.send(.report($0)) }
            .manyakOnExternalEntry {
                // 시트가 내려가는 사이 외부 진입이 연 화면 위에 채팅방을 쌓지 않습니다.
                pendingChatId = nil
                store.send(.dismissForExternalEntry)
            }
            // 삭제나 차단 요청 중에 떠나면 성공해도 알리고 이동하지 못하므로 뒤로 조작을 막고 진행을 보입니다.
            .navigationBarBackButtonHidden(state.isLeaving)
            .manyakBlocksInteractivePop(state.isLeaving)
            .overlay {
                if state.isLeaving {
                    ManyakProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.colors.surface.opacity(0.6))
                        .accessibilityLabel(
                            state.isDeleting ? StoryDetailText.deleting : StoryDetailText.blockingAuthor
                        )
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
                    case .authorBlocked:
                        toast?.show(StoryDetailText.authorBlocked, length: .short)
                        onAuthorBlocked()
                    case .authorNotBlockable: toast?.show(StoryDetailText.authorNotBlockable, length: .short)
                    case .blockAuthorFailed: toast?.show(StoryDetailText.blockAuthorFailed, length: .short)
                    case .authorUnblocked: toast?.show(StoryDetailText.authorUnblocked, length: .short)
                    case .unblockAuthorFailed: toast?.show(StoryDetailText.unblockAuthorFailed, length: .short)
                    case .openChat(let chatId):
                        if isStartSheetOnScreen {
                            pendingChatId = chatId
                        } else {
                            onOpenChat(chatId)
                        }
                    case .openPersonaCreate: onCreatePersona()
                    case .personaLimitReached: toast?.show(StoryDetailText.personaLimitReached, length: .short)
                    case .chatStartFailed: toast?.show(StoryDetailText.startChatFailed, length: .short)
                    case .chatStartAuthorBlocked: toast?.show(StoryText.chatStartAuthorBlocked, length: .short)
                    case .loginRequired(let opensStartSheet):
                        onLoginRequired { if opensStartSheet { store.send(.openStartSheet) } }
                    }
                }
            }
    }

    @ViewBuilder
    private func content(_ state: StoryDetailState) -> some View {
        switch state.content {
        case .loading:
            if state.isLoading { StoryDetailSkeleton() }
        case .notFound:
            ManyakContentUnavailableView(StoryDetailText.notFound)
        case .authorBlocked:
            ManyakContentUnavailableView(
                StoryDetailText.blockedAuthorTitle,
                description: StoryDetailText.blockedAuthorDescription
            ) {
                ManyakButton(
                    StoryDetailText.unblockAuthor,
                    role: .neutral,
                    isInProgress: state.isUnblockingAuthor
                ) {
                    store.send(.unblockAuthor)
                }
            }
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
                        onTitleBottom: { titleBottom = $0 },
                        onHeroBottom: { heroBottom in
                            let isPast = heroBottom <= barHeight
                            guard isPast != isHeroPastBar else { return }
                            withAnimation(theme.motion.expand) { isHeroPastBar = isPast }
                        }
                    )
                }
                .scrollEdgeEffectHidden(!isHeroPastBar, for: .top)
                // 표지는 상태 바와 막대 아래까지 채웁니다. 막대 위 가장자리 효과는 앱 루트가 지정한 soft 모양입니다.
                .ignoresSafeArea(edges: .top)
                .defaultScrollAnchor(Self.debugInitialAnchor)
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
    let onTitleBottom: (CGFloat) -> Void
    /// 표지 아래 끝의 스크롤 뷰 좌표입니다.
    let onHeroBottom: (CGFloat) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StoryDetailHero(detail: detail, coverFailed: coverFailed, onFailure: onCoverFailed, onOpen: onOpenThumbnail)
                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .scrollView).maxY }, action: onHeroBottom)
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
                section(StoryDetailText.info) {
                    StoryDetailMeta(detail: detail)
                }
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
