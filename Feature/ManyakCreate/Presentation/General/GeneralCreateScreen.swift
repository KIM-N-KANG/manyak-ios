import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 일반 제작 폼입니다. 일곱 탭에 스토리 프로필, 설정, 인물, 시작 상황, 주요 사건과 등록 정보를 받아 등록합니다.
///
/// 헤더는 뒤로 버튼 없이 왼쪽 제목과 임시 저장, 닫기를 둡니다. 탭은 내용 위에 고정하고 이전, 다음, 등록하기는 시스템
/// 하단 막대에 두며 키보드가 열린 동안 숨깁니다.
public struct GeneralCreateScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: GeneralCreateStore
    @State private var isVisible = false
    @FocusState private var focus: AnyHashable?
    private let onClose: () -> Void
    private let onOpenStory: (_ storyId: String, _ chatId: String?) -> Void

    /// - Parameter onOpenStory: 신규 등록이 승인되면 만들어진 스토리와 채팅을 엽니다.
    public init(
        store: GeneralCreateStore,
        onClose: @escaping () -> Void,
        onOpenStory: @escaping (_ storyId: String, _ chatId: String?) -> Void = { _, _ in }
    ) {
        _store = State(wrappedValue: store)
        self.onClose = onClose
        self.onOpenStory = onOpenStory
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            switch state.phase {
            case .loading:
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loadFailed:
                ManyakLoadFailedView(message: CreateText.text("general_editor_load_failed")) {
                    store.send(.retryLoad)
                }
            case .editing:
                GeneralTabBar(
                    selected: state.tab,
                    errorTabs: state.errorTabs,
                    isEnabled: state.canChangeTab
                ) { store.send(.selectTab($0)) }
                ManyakFormScrollView {
                    content(state)
                } bar: {
                    footer(state)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
        .funnelNavigationBar(
            title: CreateText.text(state.mode == .edit ? "general_editor_edit_title" : "general_editor_title"),
            draftSave: state.mode == .create
                ? FunnelDraftSave(status: state.draftSave.status, isEnabled: store.canSaveDraft) {
                    store.send(.saveDraft)
                } : nil
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
        .createExitConfirmation(
            warning: state.exitWarning,
            prompt: state.exitPrompt,
            onDismiss: { store.send(.dismissClose) },
            onLeave: { store.send(.confirmClose) }
        )
        .manyakConfirmationAlert(
            CreateText.text("create_remove_input_title"),
            isPresented: Binding(
                get: { store.state.pendingRemoval != nil },
                set: { if !$0 { store.send(.dismissRemoval) } }
            ),
            message: CreateText.text("create_remove_input_description"),
            confirmLabel: CreateText.text("create_remove_input_confirm"),
            isDestructive: true
        ) {
            store.send(.confirmRemoval)
        }
        .fullScreenCover(
            item: Binding(get: { store.state.cropping }, set: { if $0 == nil { store.send(.cancelCrop) } })
        ) { request in
            GeneralImageCropView(
                request: request,
                onApply: { store.send(.applyCrop($0)) },
                onCancel: { store.send(.cancelCrop) }
            )
        }
        .onChange(of: focus) { old, _ in
            if let target = old?.base as? GeneralFieldTarget { store.send(.blur(target)) }
        }
        .onEnterBackground { store.send(.enteredBackground) }
        .onAppear {
            isVisible = true
            store.send(.appeared)
            sendVisibility()
        }
        .onDisappear {
            isVisible = false
            sendVisibility()
        }
        .onChange(of: scenePhase) { sendVisibility() }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .toast(let text): toast?.show(text)
                case .close: onClose()
                case .openStory(let storyId, let chatId): onOpenStory(storyId, chatId)
                }
            }
        }
    }

    private func sendVisibility() {
        store.send(.visibilityChanged(isVisible: isVisible, isForeground: scenePhase == .active))
    }

    private func content(_ state: GeneralCreateState) -> some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: theme.spacing.section) {
                Color.clear.frame(height: 0).id(ScrollTarget.top)
                GeneralSubmissionBanner(state: state) { store.send(.retryAcceptance) }
                GeneralTabContent(context: GeneralFormContext(state: state, send: store.send, focus: $focus))
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.bottom, theme.spacing.gutter)
            .onChange(of: state.tab) {
                proxy.scrollTo(ScrollTarget.top, anchor: .top)
            }
            .onChange(of: state.scrollRequest) { _, request in
                guard let request else { return }
                // 탭이나 시작 상황을 함께 바꾼 경우 새 내용이 자리를 잡은 뒤에 옮깁니다.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(theme.motion.elementEnterMillis))
                    withAnimation { proxy.scrollTo(request.target, anchor: .center) }
                }
            }
            .onChange(of: ItemList(state)) { old, new in
                // 항목을 더하면 초점은 그대로 두고 새 항목이 보이게 스크롤만 옮깁니다.
                guard new.isSameList(as: old), new.ids.count > old.ids.count, let last = new.ids.last else { return }
                withAnimation { proxy.scrollTo(last, anchor: .top) }
            }
        }
    }

    private enum ScrollTarget: Hashable {
        case top
    }

    private func footer(_ state: GeneralCreateState) -> some View {
        let previous = GeneralTab(rawValue: state.tab.rawValue - 1)
        let isLast = state.tab == .publish
        // 수정 검토 중은 폼 위 안내가 알리므로 진행 표시 없이 막아 둡니다.
        let isSending =
            switch state.submission {
            case .submitting: true
            case .reviewing: state.mode != .edit
            case .idle, .uncertain, .acceptanceFailed: false
            }
        // 접근성 글자 크기에서는 두 버튼 문구가 꺾이지 않게 세로로 쌓습니다.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        return layout {
            if previous != nil {
                ManyakButton(CreateText.text("general_previous"), role: .neutral, fillsWidth: true) {
                    store.send(.previous)
                }
                .disabled(!state.canChangeTab)
            }
            if isLast {
                ManyakButton(
                    CreateText.text(key: state.mode == .edit ? "general_editor_save" : "general_register"),
                    isInProgress: isSending,
                    fillsWidth: true
                ) {
                    store.send(.submit)
                }
                .disabled(!state.canRegister && !isSending)
            } else {
                ManyakButton(CreateText.text("general_next"), fillsWidth: true) { store.send(.next) }
                    .disabled(!state.canChangeTab)
            }
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter)
    }
}

/// 지금 탭의 반복 항목입니다. 같은 목록에서 수가 늘면 새 항목으로 스크롤합니다.
private struct ItemList: Equatable {
    let tab: GeneralTab
    let startId: String?
    let ids: [String]

    init(_ state: GeneralCreateState) {
        tab = state.tab
        startId = state.tab == .start ? state.selectedStart?.id : nil
        ids =
            switch state.tab {
            case .supporting: state.form.supporting.map(\.id)
            case .start: state.selectedStart?.endings.map(\.id) ?? []
            case .events: state.form.mainEvents.map(\.id)
            default: []
            }
    }

    func isSameList(as other: Self) -> Bool { tab == other.tab && startId == other.startId }
}

/// 폼 위 안내입니다. 결과를 모름, 접수를 남기지 못함, 반려와 실패는 위험 안내로, 수정 검토 중은 중립 안내로 보입니다.
/// 신규 검토 중은 등록하기 버튼의 진행 표시로 보입니다.
private struct GeneralSubmissionBanner: View {
    @Environment(\.manyakTheme) private var theme
    let state: GeneralCreateState
    let onRetry: () -> Void

    private struct Content {
        let title: String
        var message: String?
        var isDanger = true
        var notes: [String] = []
        var retries = false
    }

    var body: some View {
        if let content {
            HStack(alignment: .top, spacing: theme.spacing.compact) {
                Image(content.isDanger ? ManyakIcon.alertCircle : ManyakIcon.info)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMediumStrong)
                    .foregroundStyle(content.isDanger ? theme.colors.textDanger : theme.colors.textSubtle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    // 안내 글은 한 번에 읽고 다시 시도는 따로 고를 수 있게 둡니다.
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        Text(content.title)
                            .manyakTextStyle(theme.typography.bodyMediumStrong)
                            .foregroundStyle(content.isDanger ? theme.colors.textDanger : theme.colors.text)
                        if let message = content.message {
                            Text(message)
                                .manyakTextStyle(theme.typography.bodyMedium)
                                .foregroundStyle(theme.colors.textSubtle)
                        }
                        // 사유 목록은 열린 동안 바뀌지 않아 순번을 식별자로 씁니다.
                        ForEach(Array(content.notes.enumerated()), id: \.offset) { _, note in
                            HStack(alignment: .firstTextBaseline, spacing: theme.spacing.compact) {
                                Text(verbatim: "•").accessibilityHidden(true)
                                Text(note)
                            }
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if content.retries {
                        // 누르는 영역은 그대로 두고 글자만 문구 왼쪽 끝에 맞춥니다.
                        ManyakTextButton(CreateText.text("common_retry"), tone: .neutral, action: onRetry)
                            .padding(.leading, -theme.spacing.component)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.component)
            .background(
                content.isDanger ? theme.colors.backgroundDangerSubtle : theme.colors.backgroundNeutral,
                in: theme.shapes.card
            )
            .accessibilityElement(children: .contain)
        }
    }

    private var content: Content? {
        switch state.submission {
        case .uncertain:
            return Content(title: CreateText.text("general_editor_submit_unknown"))
        case .acceptanceFailed:
            return Content(title: CreateText.text("general_editor_acceptance_failed"), retries: true)
        case .reviewing where state.mode == .edit:
            return Content(
                title: CreateText.text("general_editor_update_pending_title"),
                message: CreateText.text("general_editor_update_pending_description"),
                isDanger: false
            )
        case .idle:
            guard let notice = state.reviewNotice else { return nil }
            return Content(
                title: CreateText.text(
                    notice.kind == .failed ? "general_editor_failed_title" : "general_editor_rejected_title"
                ),
                message: Self.message(notice, isEdit: state.mode == .edit),
                notes: state.reviewNotes.map { note in
                    note.tab.map { CreateText.format("general_editor_tab_reason", GeneralText.tab($0), note.text) }
                        ?? note.text
                }
            )
        case .submitting, .reviewing:
            return nil
        }
    }

    private static func message(_ notice: GeneralReviewNotice, isEdit: Bool) -> String {
        let key =
            switch (notice.kind, notice.hasImageErrors, isEdit) {
            case (.rejected, _, false): "general_editor_rejected_create"
            case (.rejected, _, true): "general_editor_rejected_edit"
            case (.failed, true, false): "general_editor_image_create"
            case (.failed, true, true): "general_editor_image_edit"
            case (.failed, false, false): "general_editor_failed_create"
            case (.failed, false, true): "general_editor_failed_edit"
            }
        return CreateText.text(key: key)
    }
}
