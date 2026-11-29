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
    /// 채팅방 전체 높이입니다. 입력 영역의 최대 높이를 이 비율로 잡습니다. 키보드가 올라와도 줄지 않습니다.
    @State private var roomHeight: CGFloat = 0
    /// 겹침 헤더의 실제 높이입니다. 글자 크기가 바뀌면 다시 잽니다.
    @State private var headerHeight: CGFloat = 0
    private let onBack: () -> Void

    /// 입력 영역의 블럭 목록과 일반 입력칸이 차지하는 최대 높이의 비율입니다. 넘으면 그 안에서 스크롤합니다.
    static let inputHeightRatio: CGFloat = 0.2

    /// - Parameter onBack: 헤더의 뒤로 버튼입니다. 방을 연 화면으로 돌아갑니다.
    public init(store: ChatRoomStore, onBack: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onBack = onBack
    }

    public var body: some View {
        let state = store.state
        content(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .overlay(alignment: .top) {
                ChatRoomHeader(title: state.title, onBack: onBack)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                roomHeight = max(roomHeight, height)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { store.send(.appeared) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .inputLocked: toast?.show(ChatText.inputLocked, length: .short)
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
                store.send(.composer(.confirmBlockRemoval))
            }
            .manyakImageViewer(url: state.imageViewerURL) { store.send(.closeImageViewer) }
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
            ChatTranscript(items: state.transcript, topInset: headerHeight) { url, isCharacter in
                store.send(.openImage(url, isCharacter: isCharacter))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ChatComposer(
                    draft: state.composer,
                    isLocked: state.isGenerating,
                    randomSendAvailability: nil,
                    maxInputHeight: roomHeight * Self.inputHeightRatio,
                    onIntent: { store.send(.composer($0)) },
                    onSend: {}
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
