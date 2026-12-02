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
    @State private var store: GeneralCreateStore
    @FocusState private var focus: AnyHashable?
    private let onClose: () -> Void

    public init(store: GeneralCreateStore, onClose: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onClose = onClose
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
            title: CreateText.text("general_editor_title"),
            draftSave: FunnelDraftSave(status: state.draftSave.status, isEnabled: store.canSaveDraft) {
                store.send(.saveDraft)
            }
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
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
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .toast(let text): toast?.show(text)
                case .close: onClose()
                }
            }
        }
    }

    private func content(_ state: GeneralCreateState) -> some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: theme.spacing.section) {
                Color.clear.frame(height: 0).id(ScrollTarget.top)
                GeneralSubmissionBanner(submission: state.submission) { store.send(.retryAcceptance) }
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
        let isSending =
            switch state.submission {
            case .submitting, .reviewing: true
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
                    CreateText.text("general_register"),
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

/// 결과를 모르거나 접수를 기기에 남기지 못한 등록을 알립니다. 검토 중은 등록하기 버튼의 진행 표시로 보입니다.
private struct GeneralSubmissionBanner: View {
    @Environment(\.manyakTheme) private var theme
    let submission: GeneralCreateState.Submission
    let onRetry: () -> Void

    var body: some View {
        if let text {
            HStack(alignment: .top, spacing: theme.spacing.compact) {
                Image(ManyakIcon.alertCircle)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMediumStrong)
                    .foregroundStyle(theme.colors.textDanger)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(text)
                        .manyakTextStyle(theme.typography.bodyMediumStrong)
                        .foregroundStyle(theme.colors.textDanger)
                    if case .acceptanceFailed = submission {
                        // 누르는 영역은 그대로 두고 글자만 문구 왼쪽 끝에 맞춥니다.
                        ManyakTextButton(CreateText.text("common_retry"), action: onRetry)
                            .padding(.leading, -theme.spacing.component)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.component)
            .background(theme.colors.backgroundDangerSubtle, in: theme.shapes.card)
            .accessibilityElement(children: .combine)
        }
    }

    private var text: String? {
        switch submission {
        case .uncertain: CreateText.text("general_editor_submit_unknown")
        case .acceptanceFailed: CreateText.text("general_editor_acceptance_failed")
        case .idle, .submitting, .reviewing: nil
        }
    }
}
