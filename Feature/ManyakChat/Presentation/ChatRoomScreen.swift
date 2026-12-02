import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅방입니다. 시스템 내비게이션 바를 숨기고 대화 위에 겹쳐 그린 헤더를 둡니다.
///
/// 대화는 화면 끝까지 그리고 헤더의 실제 높이만큼 위 여백을 둬 첫 본문이 헤더에 가리지 않게 합니다.
public struct ChatRoomScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: ChatRoomStore
    /// 키보드 위에 남은 채팅방 높이입니다. 입력 영역은 내용만큼 자라고 이 높이를 넘으면 그 안에서 스크롤합니다.
    @State private var visibleHeight: CGFloat = 0
    /// 겹침 헤더의 실제 높이입니다. 글자 크기가 바뀌면 다시 잽니다.
    @State private var headerHeight: CGFloat = 0
    private let onBack: () -> Void

    /// - Parameter onBack: 헤더의 뒤로 버튼입니다. 방을 연 화면으로 돌아갑니다.
    #if DEBUG
        @MainActor private static var debugChatSendUsed = false
    #endif

    public init(store: ChatRoomStore, onBack: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onBack = onBack
    }

    public var body: some View {
        let state = store.state
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 키보드가 열리면 이 높이가 줄어듭니다.
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
            .background(theme.colors.surface)
            .overlay(alignment: .top) {
                ChatRoomHeader(title: state.title, onBack: onBack)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { store.send(.appeared) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .inputLocked: toast?.show(ChatText.inputLocked, length: .short)
                    case .streamFailed: toast?.show(ChatText.streamError, length: .short)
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
                onOpenImage: { url, isCharacter in store.send(.openImage(url, isCharacter: isCharacter)) },
                onSuggestion: { store.send(.suggestion($0)) }
            )
            // 헤더 높이를 안전 영역으로 넘겨 대화는 헤더 밑까지 그리되 맨 위에 붙이는 위치는 헤더 아래가 되게 합니다.
            .safeAreaPadding(.top, headerHeight)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatComposer(
                    draft: state.composer,
                    isLocked: state.isGenerating,
                    randomSendAvailability: state.randomSendAvailability,
                    maxInputHeight: max(
                        theme.sizes.input,
                        visibleHeight - headerHeight - theme.sizes.minimumTouchTarget * 2
                    ),
                    onIntent: { store.send(.composer($0)) },
                    onSend: { store.send(.send) }
                )
                .background(theme.colors.surface)
            }
        }
    }
}

/// 대화 위에 겹친 헤더입니다. 바탕은 상태 바 영역까지 덮고 버튼과 제목은 안전 영역 안에 둡니다.
struct ChatRoomHeader: View {
    @Environment(\.manyakTheme) private var theme

    let title: String?
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            ManyakIconButton(
                .arrowBack,
                accessibilityName: ChatText.back,
                size: theme.sizes.minimumTouchTarget,
                iconSize: theme.sizes.tabIcon,
                // 내비게이션 바 자리라 시스템 막대 버튼처럼 크기를 고정합니다.
                scaledLike: nil,
                action: onBack
            )
            Text(title ?? "")
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, theme.spacing.dense)
        .frame(minHeight: theme.sizes.minimumTouchTarget)
        .padding(.vertical, theme.spacing.inline)
        .background(theme.colors.surface.ignoresSafeArea(edges: .top))
    }
}
