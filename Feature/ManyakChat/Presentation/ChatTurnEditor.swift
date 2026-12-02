import ManyakDesignSystem
import SwiftUI

/// 고치는 턴의 사용자 입력 자리에 여는 편집기입니다. 입력 영역과 같은 유리 입력칸에 원래 입력을 채우고 아래 오른쪽에
/// 취소와 보내기를 둡니다. 줄바꿈 키는 줄을 바꾸고 보내기는 버튼으로만 합니다.
///
/// 입력칸은 화면 안의 글자를 기준으로 그리고 바뀔 때마다 Store에 알립니다(한글 조합 보호). 지연 목록이 화면 밖에서
/// 편집기를 지웠다 다시 만들면 Store가 가진 고치던 입력으로 다시 시작합니다.
struct ChatTurnEditor: View {
    @Environment(\.manyakTheme) private var theme

    let turnId: Int64
    let original: String
    let draft: String
    /// 다른 생성이 진행 중입니다. 고칠 수는 있지만 보내지 못합니다.
    let isLocked: Bool
    /// 처음 그릴 때만 초점을 줍니다. 스크롤로 다시 그려질 때 키보드가 저절로 올라오지 않게 합니다.
    let focusesOnAppear: Bool
    /// 늘 때마다 입력칸의 초점을 뺍니다.
    let endEditingRequest: Int
    let onFocusChange: (Bool) -> Void
    let onIntent: (ChatTurnIntent) -> Void

    @State private var text: String
    @State private var selection: TextSelection?
    @FocusState private var isFocused: Bool

    init(
        turnId: Int64,
        original: String,
        draft: String,
        isLocked: Bool,
        focusesOnAppear: Bool,
        endEditingRequest: Int,
        onFocusChange: @escaping (Bool) -> Void,
        onIntent: @escaping (ChatTurnIntent) -> Void
    ) {
        self.turnId = turnId
        self.original = original
        self.draft = draft
        self.isLocked = isLocked
        self.focusesOnAppear = focusesOnAppear
        self.endEditingRequest = endEditingRequest
        self.onFocusChange = onFocusChange
        self.onIntent = onIntent
        _text = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.component) {
            TextField("", text: textBinding, selection: $selection, axis: .vertical)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .tint(theme.colors.text)
                .focused($isFocused)
                .accessibilityLabel(ChatText.editField)
                .chatInputField()
            HStack(spacing: theme.spacing.compact) {
                Button {
                    onIntent(.cancelEdit)
                } label: {
                    Text(ChatText.editCancel)
                        .manyakTextStyle(theme.typography.labelSmall)
                        .foregroundStyle(theme.colors.text)
                        .padding(.horizontal, theme.spacing.component)
                        .frame(minHeight: theme.sizes.controlSmall)
                        .manyakMinimumTouchTarget()
                }
                .buttonStyle(.borderless)
                ManyakButton(ChatText.editSubmit, controlSize: .small) { onIntent(.submitEdit) }
                    .disabled(!canSubmit)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
        .background(theme.colors.backgroundNeutral)
        .onChange(of: isFocused) { _, focused in onFocusChange(focused) }
        .onChange(of: endEditingRequest) { isFocused = false }
        .onDisappear { onFocusChange(false) }
        .task {
            guard focusesOnAppear else { return }
            // 목록에 자리를 잡은 다음 차례에 초점을 줘야 키보드가 올라옵니다.
            await Task.yield()
            isFocused = true
            // 커서는 끝에 둡니다. 입력칸이 가진 글자의 끝을 줘야 다른 문자열의 위치로 어긋나지 않습니다.
            selection = TextSelection(insertionPoint: text.endIndex)
        }
    }

    private var canSubmit: Bool {
        !isLocked && ChatTurnEditing(turnId: 0, draft: text).canSubmit(original: original)
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { text },
            set: { value in
                text = value
                onIntent(.editDraft(turnId: turnId, text: value))
            }
        )
    }
}

/// 사용자 입력 밴드 안 오른쪽 아래의 입력 수정 버튼입니다. AI 응답 아래 버튼과 같은 모양과 간격입니다.
struct ChatEditButton: View {
    @Environment(\.manyakTheme) private var theme

    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        ManyakIconButton(
            .pen,
            accessibilityName: ChatText.edit,
            size: theme.sizes.controlSmall,
            iconSize: theme.sizes.iconSmall,
            scaledLike: theme.typography.bodyReading,
            tint: \.textSubtle,
            action: action
        )
        .disabled(isLocked)
    }
}

extension View {
    /// 다시 생성과 입력 수정의 확인 알림창입니다. 뒤 턴이 사라지는 입력 수정만 파괴 역할입니다.
    func chatTurnConfirmationAlert(
        _ confirmation: ChatTurnConfirmation?,
        onIntent: @escaping (ChatTurnIntent) -> Void
    ) -> some View {
        modifier(ChatTurnConfirmationAlert(confirmation: confirmation, onIntent: onIntent))
    }
}

private struct ChatTurnConfirmationAlert: ViewModifier {
    let confirmation: ChatTurnConfirmation?
    let onIntent: (ChatTurnIntent) -> Void
    /// 마지막으로 띄운 확인입니다. 알림창이 닫히는 동안 문구가 비지 않게 Store가 비운 뒤에도 남깁니다.
    @State private var shown: ChatTurnConfirmation?

    func body(content: Content) -> some View {
        let copy = (confirmation ?? shown).map(ChatTurnConfirmationCopy.init)
        content
            .manyakConfirmationAlert(
                copy?.title ?? "",
                isPresented: Binding(
                    get: { confirmation != nil },
                    set: { if !$0 { onIntent(.cancelConfirmation) } }
                ),
                message: copy?.message,
                confirmLabel: copy?.confirm ?? "",
                isDestructive: copy?.isDestructive ?? false
            ) {
                if let target = confirmation ?? shown { onIntent(.confirm(target)) }
            }
            .onChange(of: confirmation, initial: true) { _, value in
                if let value { shown = value }
            }
    }
}

/// 턴 확인 알림창의 문구와 역할입니다. 뒤 턴이 사라지는 입력 수정만 파괴 역할입니다.
struct ChatTurnConfirmationCopy: Equatable {
    let title: String
    let message: String
    let confirm: String
    let isDestructive: Bool

    init(_ confirmation: ChatTurnConfirmation) {
        switch confirmation {
        case .regenerate:
            title = ChatText.regenerateConfirmTitle
            message = ChatText.responseReplaced
            confirm = ChatText.regenerateConfirm
            isDestructive = false
        case .edit(_, _, let laterTurnCount):
            title = ChatText.editConfirmTitle
            message = laterTurnCount > 0 ? ChatText.editLaterTurns(laterTurnCount) : ChatText.responseReplaced
            confirm = ChatText.editConfirm
            isDestructive = laterTurnCount > 0
        case .fork:
            title = ChatText.forkConfirmTitle
            message = ChatText.forkConfirmDescription
            confirm = ChatText.forkConfirm
            isDestructive = false
        }
    }
}
