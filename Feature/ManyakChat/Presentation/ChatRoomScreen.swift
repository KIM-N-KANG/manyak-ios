import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅방입니다. 헤더는 시스템 내비게이션 바이고 입력 영역은 시스템 하단 막대라 대화가 둘 뒤로 지나갑니다.
///
/// 대화의 빈 곳을 누르면 키보드가 열려 있을 때는 키보드만 닫고, 아니면 내비게이션 바를 숨기거나 보입니다.
public struct ChatRoomScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store: ChatRoomStore
    /// 키보드 위에 남은 채팅방 높이입니다. 입력 영역은 이 높이의 일부까지만 자라고 넘으면 그 안에서 스크롤합니다.
    @State private var visibleHeight: CGFloat = 0
    /// 빈 곳을 눌러 내비게이션 바를 숨겼습니다. 방을 열기 전에는 숨기지 않습니다.
    @State private var headerHidden = false
    /// 입력칸에 초점이 있습니다.
    @State private var isEditing = false
    /// 늘 때마다 입력칸의 초점을 뺍니다.
    @State private var endEditingRequest = 0
    /// 실패를 알릴 때마다 늘려 햅틱을 줍니다.
    @State private var failureCount = 0
    #if DEBUG
        @MainActor private static var debugChatSendUsed = false
    #endif

    public init(store: ChatRoomStore) {
        _store = State(wrappedValue: store)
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
            .toolbar {
                if state.content == .room {
                    if let model = state.selectedModel {
                        ToolbarItem(placement: .topBarTrailing) {
                            ChatModelButton(name: model.name) { store.send(.modelTapped) }
                        }
                        ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        ManyakToolbarButton(.moreHorizontal, accessibilityName: ChatText.menu) {
                            store.send(.menuTapped)
                        }
                    }
                }
            }
            .toolbarVisibility(headerHidden && state.content == .room ? .hidden : .visible, for: .navigationBar)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000),
                value: headerHidden
            )
            .sensoryFeedback(.impact(flexibility: .soft), trigger: state.sentCount)
            .sensoryFeedback(.error, trigger: failureCount)
            // 입력 중에 방이 실패로 바뀌면 입력 영역이 초점을 알리지 못한 채 사라집니다.
            .onChange(of: state.content == .room) { _, isRoom in
                if !isRoom { isEditing = false }
            }
            .onAppear { store.send(.appeared) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .inputLocked: toast?.show(ChatText.inputLocked, length: .short)
                    case .streamFailed:
                        failureCount += 1
                        toast?.show(ChatText.streamError, length: .short)
                    // 이프 부족 시트는 채팅 메뉴 작업에서 붙입니다. 보낸 입력은 이미 되살렸습니다.
                    case .creditShortage: break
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
            .manyakConfirmationAlert(
                ChatText.regenerateConfirmTitle,
                isPresented: Binding(
                    get: { store.state.pendingTurnConfirmation != nil },
                    set: { if !$0 { store.send(.turn(.cancelConfirmation)) } }
                ),
                message: ChatText.responseReplaced,
                confirmLabel: ChatText.regenerateConfirm
            ) {
                if let confirmation = store.state.pendingTurnConfirmation { store.send(.turn(.confirm(confirmation))) }
            }
            .manyakImageViewer(url: state.imageViewerURL) { store.send(.closeImageViewer) }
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
                #endif
            }
    }

    @ViewBuilder
    private func content(_ state: ChatRoomState) -> some View {
        switch state.content {
        case .loading:
            ManyakProgressView()
                .manyakAppearsAfterDelay()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ManyakLoadFailedView(message: ChatText.loadError) { store.send(.retry) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .room:
            ChatTranscript(
                items: state.transcript,
                anchor: state.transcriptAnchor,
                keepsSpaceAfterGeneration: state.lastGenerationConfirmed,
                isLocked: state.isGenerating,
                regenerableTurnId: state.regenerableTurnId,
                onRegenerate: { store.send(.turn(.regenerate(turnId: $0))) },
                onOpenImage: { url, isCharacter in store.send(.openImage(url, isCharacter: isCharacter)) },
                onSuggestion: { store.send(.suggestion($0)) },
                onEmptyTap: {
                    if isEditing {
                        endEditingRequest += 1
                    } else {
                        headerHidden.toggle()
                    }
                }
            )
            .safeAreaBar(edge: .bottom, spacing: 0) {
                ChatComposer(
                    draft: state.composer,
                    isLocked: state.isGenerating,
                    randomSendAvailability: state.randomSendAvailability,
                    // 큰 글자에서도 대화가 보이도록 입력 영역은 남은 높이의 일부까지만 자랍니다.
                    maxInputHeight: max(theme.sizes.input, visibleHeight * theme.sizes.chatComposerMaxHeightRatio),
                    endEditingRequest: endEditingRequest,
                    onEditingChange: { isEditing = $0 },
                    onIntent: { store.send(.composer($0)) },
                    onSend: { store.send(.send) }
                )
            }
        }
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
