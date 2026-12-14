import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 채팅방이 앱 라우터에 맡기는 이동입니다.
public enum ChatRoomDestination: Equatable, Sendable {
    /// 같은 탭 스택에 이프 충전 화면(무료 충전 탭)을 쌓습니다.
    case creditCharge
    /// 지금 방을 새 채팅이나 포크로 만든 방으로 바꿉니다. 뒤로 가면 지금 방을 열었던 화면입니다.
    case replaceChat(chatId: String)
    /// 지운 방을 걷고 채팅 탭 루트로 갑니다.
    case chatDeleted
}

/// 채팅방입니다. 헤더는 시스템 내비게이션 바이고 입력 영역은 시스템 하단 막대라 대화가 둘 뒤로 지나갑니다.
///
/// 내비게이션 바는 늘 보입니다. 대화의 빈 곳을 누르면 키보드가 열려 있을 때 키보드만 닫습니다.
public struct ChatRoomScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var store: ChatRoomStore
    /// 키보드 위에 남은 채팅방 높이입니다. 입력 영역은 이 높이의 일부까지만 자라고 넘으면 그 안에서 스크롤합니다.
    @State private var visibleHeight: CGFloat = 0
    /// 입력칸에 초점이 있습니다.
    @State private var isEditing = false
    /// 입력 수정 편집기에 초점이 있습니다.
    @State private var isEditorFocused = false
    /// 방을 연 뒤 사용자가 입력 영역이나 추천으로 입력을 바꿨습니다. 바꾸는 그 갱신에서 세워야 그 갱신의 높이 변화를
    /// 입력 영역이 자란 것으로 봅니다.
    @State private var hasEditedComposer = false
    /// 늘 때마다 입력칸의 초점을 뺍니다.
    @State private var endEditingRequest = 0
    /// 실패를 알릴 때마다 늘려 햅틱을 줍니다.
    @State private var failureCount = 0
    /// 공유 시트에 넘길 글입니다. 공유 시트가 닫히면 비웁니다.
    @State private var shareMessage: ChatShareMessage?
    /// 막대의 모델 버튼입니다. 방이 열려 모델이 정해지면 메뉴 버튼에서 갈라져 나오도록 따로 둡니다.
    @State private var barModel: ChatModel?
    /// 투어가 가리키는 입력 영역 버튼의 자리입니다.
    @State private var tourTargets = ChatTourTargets()
    /// 투어 덮개의 표시입니다. Store의 투어를 따라가되 덮개가 시트처럼 올라오지 않게 모션 없이 바꿉니다.
    @State private var isTourPresented = false
    /// 시스템이 닫았지만 Store에 아직 반영되지 않은 시트입니다.
    @State private var sheetDismissal = ChatSheetDismissal()
    private let onNavigate: (ChatRoomDestination) -> Void
    #if DEBUG
        @MainActor private static var debugChatSendUsed = false
    #endif

    public init(store: ChatRoomStore, onNavigate: @escaping (ChatRoomDestination) -> Void) {
        _store = State(wrappedValue: store)
        self.onNavigate = onNavigate
    }

    public var body: some View {
        let state = store.state
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 키보드가 열리면 이 높이가 줄어듭니다.
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
            .background(theme.colors.surface)
            .navigationTitle(state.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: state.content == .room ? state.selectedModel : nil) {
                let model = store.state.content == .room ? store.state.selectedModel : nil
                if barModel == nil, model != nil {
                    // 방을 처음 열면 대화가 자리를 잡고 나타난 뒤에 갈라져 나옵니다. 같은 갱신에서 애니메이션으로 넣으면 대화의
                    // 첫 배치까지 애니메이션 안에서 일어나, 끝으로 옮기는 스크롤이 중간에서 멈췄습니다.
                    try? await Task.sleep(for: .milliseconds(theme.motion.contentRevealMillis * 2))
                    guard !Task.isCancelled else { return }
                }
                withAnimation(theme.motion.toolbarItemMorph) { barModel = model }
            }
            // 시스템 막대는 뒤로 어두운 이미지가 지나가면 라이트 모드에서도 막대만 다크 모양으로 바뀝니다. 앱의 모양에 고정합니다.
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            // 메뉴는 방을 열기 전에도 두어 화면이 쌓일 때 막대가 뒤로 버튼과 함께 변형하며 들입니다. 모델 이름은 방을 연 뒤에
            // 메뉴 버튼에서 갈라져 나옵니다.
            .toolbar {
                if let model = barModel {
                    ToolbarItem(placement: .topBarTrailing) {
                        ChatModelButton(name: model.name) { store.send(.settings(.openResponse)) }
                            .disabled(state.menu.isDeleting)
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ManyakToolbarButton(.moreHorizontal, accessibilityName: ChatText.menu) { store.send(.menu(.open)) }
                        .disabled(state.content != .room || state.menu.isDeleting)
                        // 막대의 모양은 테마를 바꾼 뒤 늦게 따라와, 아이콘이 바꾸기 전 색으로 남습니다.
                        .environment(\.colorScheme, colorScheme)
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: state.sentCount)
            .sensoryFeedback(.error, trigger: failureCount)
            // 입력 중에 방이 실패로 바뀌면 입력 영역이 초점을 알리지 못한 채 사라집니다.
            .onChange(of: state.content == .room) { _, isRoom in
                if !isRoom { (isEditing, isEditorFocused, hasEditedComposer) = (false, false, false) }
            }
            // 고치는 동안 입력 영역이 초점을 알리지 못한 채 사라집니다.
            .onChange(of: state.isEditorOpen) { _, isEditingTurn in
                if isEditingTurn { isEditing = false }
            }
            .onAppear { store.send(.appeared) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .inputLocked: toast?.show(ChatText.inputLocked, length: .short)
                    case .streamFailed:
                        failureCount += 1
                        toast?.show(ChatText.streamError, length: .short)
                    case .openCreditCharge: onNavigate(.creditCharge)
                    case .openChat(let chatId): onNavigate(.replaceChat(chatId: chatId))
                    case .newChatFailed: toast?.show(ChatText.newChatFailed, length: .short)
                    case .forkFailed: toast?.show(ChatText.forkFailed, length: .short)
                    case .share(let message): shareMessage = message
                    case .shareFailed: toast?.show(ChatText.shareFailed, length: .short)
                    case .deleted:
                        toast?.show(ChatText.deleted, length: .short)
                        onNavigate(.chatDeleted)
                    case .deleteFailed: toast?.show(ChatText.deleteFailed, length: .short)
                    case .historyRefreshFailed: toast?.show(CreditText.refreshFailed, length: .short)
                    case .attendance(let outcome): toast?.show(outcome.message, length: .short)
                    case .modelChangeFailed: toast?.show(ChatText.modelChangeFailed, length: .short)
                    case .longResponseChangeFailed: toast?.show(ChatText.longResponseChangeFailed, length: .short)
                    }
                }
            }
            .manyakConfirmationAlert(
                ChatText.removeBlockTitle,
                isPresented: Binding(
                    get: { store.state.pendingBlockRemoval != nil },
                    set: { if !$0 { store.send(.composer(.cancelBlockRemoval)) } }
                ),
                message: ChatText.removeBlockDescription,
                confirmLabel: ChatText.removeBlockConfirm,
                isDestructive: true
            ) {
                if let id = store.state.pendingBlockRemoval { store.send(.composer(.confirmBlockRemoval(id: id))) }
            }
            .manyakConfirmationAlert(
                ChatText.fillConfirmTitle,
                isPresented: Binding(
                    get: { store.state.pendingFill != nil },
                    set: { if !$0 { store.send(.suggestion(.cancelFill)) } }
                ),
                message: ChatText.fillConfirmDescription,
                confirmLabel: ChatText.fillConfirm
            ) {
                if let position = store.state.pendingFill { store.send(.suggestion(.confirmFill(position: position))) }
            }
            .chatTurnConfirmationAlert(store.state.pendingTurnConfirmation) { store.send(.turn($0)) }
            .manyakConfirmationAlert(
                ChatText.deleteTitle,
                isPresented: Binding(
                    get: { store.state.menu.isDeleteConfirmPresented },
                    set: { if !$0 { store.send(.menu(.cancelDelete)) } }
                ),
                message: ChatText.deleteDescription,
                confirmLabel: ChatText.delete,
                isDestructive: true
            ) {
                store.send(.menu(.confirmDelete))
            }
            .manyakOptionsSheet(
                isPresented: sheetBinding(.menu),
                title: ChatText.menu,
                options: ChatMenuItem.options(
                    hasStory: state.detail?.hasStory == true,
                    menu: state.menu,
                    isForking: state.isForking
                ),
                onChoose: { store.send(.menu($0.intent)) },
                header: { choose in
                    ChatMenuCreditCard(balance: store.credits.memberCredit?.balance, onChoose: choose)
                }
            )
            .sheet(isPresented: sheetBinding(.history)) {
                if let history = store.state.menu.history {
                    ChatCreditHistorySheet(history: history, refreshCount: store.state.menu.historyRefreshCount) {
                        store.send(.menu($0))
                    }
                }
            }
            .sheet(isPresented: sheetBinding(.settings(.response))) {
                ChatResponseSheet(
                    models: store.state.models,
                    selectedCode: store.state.selectedModel?.code,
                    longResponse: store.state.settings.longResponse,
                    trials: store.trials?.trials
                ) { intent in
                    // 모델을 고르면 저장 결과를 기다리지 않고 바로 닫습니다. 이미 고른 모델이어도 닫습니다.
                    if case .selectModel = intent { store.send(.settings(.close)) }
                    store.send(.settings(intent))
                }
                .manyakSheetContent(title: ChatText.responseTitle) { store.send(.settings(.close)) }
            }
            .sheet(isPresented: sheetBinding(.settings(.settings))) {
                let state = store.state
                ChatSettingsSheetContent(
                    realtimeImage: state.realtimeImageEnabled,
                    choicesEnabled: state.choicesEnabled,
                    blockInput: state.composer.mode == .block,
                    isImageGuidePresented: state.settings.isImageGuidePresented,
                    imageCost: ChatTurnCost(
                        model: nil,
                        policy: store.policies?.policy,
                        trials: store.trials?.trials,
                        realtimeImage: true
                    ).image,
                    showsImageNotice: store.trials?.trials?.chatImage.isFree == false
                ) { store.send(.settings($0)) }
                // 안내가 열린 동안은 끌어내리기, 바깥 탭과 닫기 버튼으로 닫지 못합니다.
                .manyakSheetContent(title: ChatText.settingsTitle, isLocked: state.settings.isImageGuidePresented) {
                    store.send(.settings(.close))
                }
            }
            .manyakCreditShortageSheet(
                ManyakCreditShortageSheetModel(
                    isPresented: state.shortage.isPresented,
                    showsAttendance: state.shortage.sheet?.showsAttendance ?? false,
                    isClaimingAttendance: state.shortage.sheet?.phase == .claimingAttendance,
                    isCharging: state.shortage.sheet?.phase == .charging
                ),
                onCharge: { store.send(.shortage(.charge)) },
                onClaimAttendance: { store.send(.shortage(.claimAttendance)) },
                onClose: { store.send(.shortage(.close)) }
            )
            .storyReportSheet(state.report) { store.send(.report($0)) }
            .manyakOnExternalEntry {
                shareMessage = nil
                store.send(.dismissForExternalEntry)
            }
            .background {
                ChatSharePresenter(message: shareMessage) { shareMessage = nil }
                    .accessibilityHidden(true)
            }
            // 삭제 요청 중에 떠나면 성공해도 채팅 탭으로 가지 못하므로 방 전체 조작과 뒤로 조작을 막고 진행을 보입니다.
            .navigationBarBackButtonHidden(state.menu.isDeleting)
            // 투어는 건너뛰기, 다음, 완료로만 끝나고 방을 떠나지 않습니다. 시스템 뒤로 버튼은 덮개가 덮어 누를 수 없습니다.
            .manyakBlocksInteractivePop(state.menu.isDeleting || state.tour != nil)
            .overlay {
                if state.menu.isDeleting {
                    ZStack {
                        Color.clear.contentShape(Rectangle())
                        ManyakProgressView()
                            .manyakAppearsAfterDelay()
                            .accessibilityLabel(ChatText.deleting)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .manyakImageViewer(url: state.imageViewerURL) { store.send(.closeImageViewer) }
            // 덮개는 내비게이션 바와 상태 바까지 덮어야 해서 화면 안 덮개가 아니라 전체 화면 표시로 그립니다. 뒤 화면은 터치와
            // VoiceOver에서 빠집니다.
            .onChange(of: state.tour != nil, initial: true) { _, isOpen in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { isTourPresented = isOpen }
            }
            .fullScreenCover(isPresented: Binding(get: { isTourPresented }, set: { _ in })) {
                Group {
                    if let tour = store.state.tour {
                        ChatTourOverlay(tour: tour, targets: tourTargets) { store.send(.tour($0)) }
                    }
                }
                .presentationBackground(.clear)
            }
            .onChange(of: state.detail != nil) { _, hasDetail in
                #if DEBUG
                    // 화면 누르기 도구 없이 실제 전송을 확인하도록 `-debugChatSend "<입력>"`이 방을 연 뒤 한 번 보냅니다.
                    // `-debugChatGeneration <writing|scene|streaming>`은 서버에 보내지 않고 진행 블록만 그립니다.
                    if hasDetail, let preview = UserDefaults.standard.string(forKey: "debugChatGeneration") {
                        var view = ChatGenerationView(
                            kind: .continue,
                            userInput: "조심스럽게 주변을 둘러본다",
                            realtimeImage: preview == "scene"
                        )
                        if preview == "streaming" { view.pieces = [.text("검사장은 한순간 숨소리조차 사라진 듯 *조용해졌다.*")] }
                        store.send(.debugPreviewGeneration(view))
                    }
                    if hasDetail, !Self.debugChatSendUsed,
                        let text = UserDefaults.standard.string(forKey: "debugChatSend"),
                        let id = store.state.composer.blocks.last?.id ?? (store.state.composer.mode == .plain ? 0 : nil)
                    {
                        // 실행 인자는 지울 수 없어 실행마다 한 번만 보냅니다.
                        Self.debugChatSendUsed = true
                        if store.state.composer.mode == .plain {
                            store.send(.composer(.editPlain(text)))
                        } else {
                            store.send(.composer(.editBlock(id: id, text: text)))
                        }
                        store.send(.send)
                    }
                    // `-debugChatRegenerate <ask|confirm>`은 마지막 턴의 다시 생성을 눌러 확인 창을 열고, confirm이면 확정까지 합니다.
                    if hasDetail, !Self.debugChatSendUsed,
                        let mode = UserDefaults.standard.string(forKey: "debugChatRegenerate"),
                        let turnId = store.state.regenerableTurnId
                    {
                        Self.debugChatSendUsed = true
                        store.send(.turn(.regenerate(turnId: turnId)))
                        if mode == "confirm" { store.send(.turn(.confirm(.regenerate(turnId: turnId)))) }
                    }
                    // `-debugChatEdit <open|draft|ask|confirm>`은 `-debugChatEditTurn <순번>`(기본은 끝에서 두 번째) 턴의
                    // 입력 수정 버튼을 눌러 편집기를 열고, draft면 입력을 고치고, ask면 보내기로 확인 창을 열고, confirm이면 확정합니다.
                    if hasDetail, !Self.debugChatSendUsed,
                        let mode = UserDefaults.standard.string(forKey: "debugChatEdit"),
                        let turns = store.state.detail?.turns, !turns.isEmpty
                    {
                        Self.debugChatSendUsed = true
                        let order = UserDefaults.standard.integer(forKey: "debugChatEditTurn")
                        let index = min(max(order > 0 ? order - 1 : turns.count - 2, 0), turns.count - 1)
                        let turnId = turns[index].id
                        let edited = "고친 입력. 문을 천천히 연다"
                        store.send(.turn(.edit(turnId: turnId)))
                        if mode != "open" { store.send(.turn(.editDraft(turnId: turnId, text: edited))) }
                        if mode == "ask" || mode == "confirm" { store.send(.turn(.submitEdit)) }
                        if mode == "confirm" {
                            let later = turns.count - 1 - index
                            store.send(.turn(.confirm(.edit(turnId: turnId, userInput: edited, laterTurnCount: later))))
                        }
                    }
                    // `-debugChatFork <ask|confirm>`은 응답이 있는 턴 가운데 `-debugChatForkTurn <순번>`(기본은 첫 턴) 턴의
                    // 여기서 새 채팅을 눌러 확인 창을 열고, confirm이면 확정합니다.
                    if hasDetail, !Self.debugChatSendUsed,
                        let mode = UserDefaults.standard.string(forKey: "debugChatFork"),
                        let turns = store.state.detail?.turns.filter({ !$0.aiOutput.isBlank }), !turns.isEmpty
                    {
                        Self.debugChatSendUsed = true
                        let order = UserDefaults.standard.integer(forKey: "debugChatForkTurn")
                        let turnId = turns[min(max(order - 1, 0), turns.count - 1)].id
                        store.send(.turn(.fork(turnId: turnId)))
                        if mode == "confirm" { store.send(.turn(.confirm(.fork(turnId: turnId)))) }
                    }
                    // `-debugChatSettings <response|settings>`는 헤더의 모델 버튼이나 입력 영역의 설정 버튼을 누른 뒤의 시트를 엽니다.
                    if hasDetail, !Self.debugChatSendUsed,
                        let sheet = UserDefaults.standard.string(forKey: "debugChatSettings")
                    {
                        Self.debugChatSendUsed = true
                        store.send(.settings(sheet == "response" ? .openResponse : .openSettings))
                    }
                    // `-debugChatMenu <open|history|shortage|delete|deleting|report>`는 메뉴 시트를 열거나
                    // 메뉴 항목을 누른 뒤의 화면을 엽니다.
                    if hasDetail, !Self.debugChatSendUsed,
                        let item = UserDefaults.standard.string(forKey: "debugChatMenu")
                    {
                        Self.debugChatSendUsed = true
                        switch item {
                        case "open": store.send(.menu(.open))
                        case "history": store.send(.menu(.openHistory))
                        case "shortage": store.send(.shortage(.open))
                        case "delete": store.send(.menu(.delete))
                        case "deleting": store.send(.menu(.confirmDelete))
                        case "report": store.send(.menu(.report))
                        default: break
                        }
                    }
                #endif
            }
    }

    /// 진행 표시가 사라지는 시간이자 그 뒤 대화가 나타나는 시간입니다.
    private var revealSeconds: Double {
        Double(theme.motion.contentRevealMillis) / 1000
    }

    /// 입력 영역이 아래로 내려가 숨거나 다시 올라오는 움직임입니다.
    private func composerMotion(isShowing: Bool) -> Animation {
        isShowing
            ? theme.motion.settle(millis: theme.motion.elementEnterMillis)
            : .easeIn(duration: Double(theme.motion.elementExitMillis) / 1000)
    }

    private func sheetBinding(_ sheet: ChatRoomSheet) -> Binding<Bool> {
        Binding(
            get: { sheetDismissal.isPresented(sheet, in: store.state) },
            set: {
                // 두 설정 시트는 한 상태를 나눠 쓰므로 다른 시트로 바뀌어 닫힌 쪽은 보내지 않습니다.
                guard !$0, store.state.presents(sheet) else { return }
                sheetDismissal.dismiss(sheet, in: store.state)
                store.send(sheet.close)
            }
        )
    }

    @ViewBuilder
    private func content(_ state: ChatRoomState) -> some View {
        switch state.content {
        case .loading:
            // Android처럼 가운데 진행 표시를 두고, 불러온 대화는 진행 표시가 사라진 뒤 페이드로 나타납니다. 대화는 그 사이
            // 보이지 않는 동안 끝 위치를 잡아 위치를 맞추는 움직임이 보이지 않습니다. 300ms 안에 끝나면 진행 표시는 없습니다.
            ManyakProgressView()
                .manyakAppearsAfterDelay()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity.animation(reduceMotion ? nil : .easeOut(duration: revealSeconds)))
        case .failed:
            ManyakLoadFailedView(message: ChatText.loadError) { store.send(.retry) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .room:
            ChatTranscript(
                items: state.transcript,
                anchor: state.transcriptAnchor,
                keepsSpaceAfterGeneration: state.lastGenerationConfirmed,
                isLocked: state.isLocked,
                isForkLocked: state.isForkLocked,
                regenerableTurnId: state.regenerableTurnId,
                editing: state.editing,
                endEditingRequest: endEditingRequest,
                onEditorFocusChange: { isEditorFocused = $0 },
                onTurn: { store.send(.turn($0)) },
                onOpenImage: { url, isCharacter in store.send(.openImage(url, isCharacter: isCharacter)) },
                onSuggestion: {
                    hasEditedComposer = true
                    store.send(.suggestion($0))
                },
                onEmptyTap: {
                    if isEditing || isEditorFocused { endEditingRequest += 1 }
                },
                hasEditedComposer: hasEditedComposer
            )
            // 모드 바꾸기처럼 입력 영역 밖에서 바뀐 입력도 사용자가 바꾼 것입니다.
            .onChange(of: state.composer) { hasEditedComposer = true }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                // 보낸 입력을 고치는 동안은 편집기가 입력을 받으므로 아래 입력 영역을 내려 숨기고, 취소하거나 보내면 다시 올립니다.
                // 입력 영역의 글은 Store가 가지고 있어 다시 나타나도 그대로입니다.
                VStack(spacing: 0) {
                    if !state.isEditorOpen {
                        ChatComposer(
                            draft: state.composer,
                            isLocked: state.isLocked,
                            randomSendAvailability: state.randomSendAvailability,
                            cost: ChatCostSummary(
                                cost: store.nextTurnCost,
                                modelName: state.selectedModel?.name,
                                longResponse: state.settings.longResponse,
                                isCovered: state.settings.sheet != nil
                            ),
                            // 큰 글자에서도 대화가 보이도록 입력 영역은 남은 높이의 일부까지만 자랍니다.
                            maxInputHeight: max(
                                theme.sizes.input,
                                visibleHeight * theme.sizes.chatComposerMaxHeightRatio
                            ),
                            endEditingRequest: endEditingRequest,
                            onEditingChange: { isEditing = $0 },
                            onIntent: {
                                hasEditedComposer = true
                                store.send(.composer($0))
                            },
                            onSettings: { store.send(.settings(.openSettings)) },
                            onSend: { store.send(.send) }
                        )
                        .environment(\.chatTourTargets, tourTargets)
                        .transition(composerTransition)
                    }
                }
                .animation(composerMotion(isShowing: !state.isEditorOpen), value: state.isEditorOpen)
                // 헤더와 같은 이유로, 다크로 바뀐 하단 막대가 넘기는 모양 대신 화면의 모양을 씁니다.
                .environment(\.colorScheme, colorScheme)
            }
            // 칸 목록은 막대 안에 두면 잘린 칸까지 가장자리 효과의 모양에 들어가므로 막대 밖에 겹쳐 그립니다.
            .chatComposerBlockListHost(
                isComposerShown: !state.isEditorOpen,
                removal: composerTransition,
                animation: composerMotion(isShowing: !state.isEditorOpen)
            )
            // 불러온 대화와 입력 영역은 진행 표시가 다 사라진 뒤 함께 나타납니다.
            .transition(
                .opacity.animation(reduceMotion ? nil : .easeIn(duration: revealSeconds).delay(revealSeconds))
            )
        }
    }
}

extension ChatRoomScreen {
    /// 입력 영역이 숨거나 다시 나타나는 전환입니다. 막대 밖에 겹쳐 그리는 칸 목록도 같은 전환을 씁니다.
    fileprivate var composerTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
}

/// 헤더의 모델 버튼입니다. 지금 모델 이름을 보이고 누르면 모델을 고릅니다.
///
/// 앱 글자 스타일을 풀어 시스템 막대 글자로 보입니다. 바탕, 터치 영역과 간격은 시스템이 줍니다.
private struct ChatModelButton: View {
    @Environment(\.manyakTheme) private var theme

    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.inline) {
                Text(name)
                    .lineLimit(1)
                    .foregroundStyle(theme.colors.text)
                Image(ManyakIcon.chevronDown)
                    .resizable()
                    .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
        .font(nil)
        .lineHeight(nil)
        .tracking(0)
        .accessibilityLabel(ChatText.modelOpen(name))
    }
}
