import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅방 아래의 입력 영역입니다. 블럭 입력은 칸마다 상자가 따로이고 일반 입력은 입력칸과 툴바를 한 테두리로 감쌉니다.
///
/// 입력칸은 화면 안의 글자를 기준으로 그리고 바뀔 때마다 Store에 알립니다. Store가 내용을 통째로 바꾸면(`revision`)
/// 그때만 Store의 글자를 받아 한글 조합 중인 글자를 덮어쓰지 않습니다. 키보드의 줄바꿈은 줄바꿈이고 전송은 버튼으로만 합니다.
struct ChatComposer: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var blockTexts: [Int: String] = [:]
    @State private var plainText = ""
    @State private var plainSelection: TextSelection?
    @State private var appliedRevision: Int?
    @FocusState private var focus: ChatComposerFocus?

    let draft: ChatComposerDraft
    let isLocked: Bool
    /// 입력이 비었을 때 보낼 추천이 있는지입니다. 추천이 꺼져 있으면 `nil`입니다.
    let randomSendAvailability: Bool?
    /// 블럭 목록과 일반 입력칸의 최대 높이입니다. 넘으면 그 안에서 스크롤합니다.
    let maxInputHeight: CGFloat
    let onIntent: (ChatComposerIntent) -> Void
    let onSend: () -> Void

    var body: some View {
        Group {
            switch draft.mode {
            case .block: blockComposer
            case .plain: plainComposer
            }
        }
        .onChange(of: draft.revision, initial: true) { _, revision in
            guard appliedRevision != revision else { return }
            appliedRevision = revision
            blockTexts = Dictionary(uniqueKeysWithValues: draft.blocks.map { ($0.id, $0.text) })
            plainText = draft.plainText
            // 선택 범위는 바꾸기 전 글자 기준이라 버립니다.
            plainSelection = nil
        }
        .onChange(of: draft.blocks.map(\.id)) { _, ids in
            // 지운 칸의 글자를 남기지 않습니다.
            blockTexts = blockTexts.filter { ids.contains($0.key) }
        }
        .onChange(of: isLocked) { _, locked in
            // 전송으로 잠기면 편집을 끝냅니다.
            if locked { focus = nil }
        }
    }

    // MARK: 블럭 입력

    private var blockComposer: some View {
        VStack(spacing: 0) {
            if !draft.blocks.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: theme.spacing.compact) {
                            ForEach(draft.blocks) { block in
                                blockRow(block)
                                    .id(block.id)
                                    .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .opacity))
                            }
                        }
                        // 칸 추가와 삭제만 움직이고 내용을 통째로 바꿀 때(`revision`)는 칸별 모션 없이 바꿉니다.
                        .animation(
                            appliedRevision == draft.revision
                                ? .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000) : nil,
                            value: draft.blocks.map(\.id)
                        )
                        .padding(.horizontal, theme.spacing.gutter)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: maxInputHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .onChange(of: draft.blocks.last?.id) { old, new in
                        // 새 칸이 생기면 목록 끝까지 따라 내려갑니다.
                        guard let new, let old, new > old else { return }
                        withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                            proxy.scrollTo(new, anchor: .bottom)
                        }
                    }
                }
                .padding(.bottom, theme.spacing.compact)
            }
            toolbar
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.bottom, theme.spacing.gutter)
        }
    }

    private func blockRow(_ block: ChatInputBlock) -> some View {
        let tint = block.kind == .situation ? theme.colors.textNarration : theme.colors.text
        let label = blockLabel(block).foregroundStyle(isLocked ? theme.colors.textDisabled : tint)
        let field = ComposerTextField(
            text: blockBinding(block.id),
            prompt: block.kind == .situation ? ChatText.situationPlaceholder : ChatText.dialoguePlaceholder,
            lineLimit: 4,
            tint: tint,
            isLocked: isLocked,
            focus: $focus,
            focusValue: .block(block.id)
        )
        .accessibilityLabel(blockName(block))
        return HStack(alignment: .center, spacing: theme.spacing.inline) {
            Group {
                // 접근성 크기에서는 라벨을 입력칸 위로 올려 안내 문구가 쓸 폭을 남깁니다.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        label
                        field
                    }
                } else {
                    HStack(alignment: .center, spacing: theme.spacing.controlHorizontal) {
                        label
                        field
                    }
                }
            }
            .composerField(isFocused: focus == .block(block.id))
            ManyakIconButton(
                .close,
                accessibilityName: ChatText.removeBlock,
                size: theme.sizes.controlSmall,
                iconSize: theme.sizes.iconSmall,
                scaledLike: theme.typography.bodyMedium,
                tint: \.textSubtle
            ) {
                remove(block)
            }
            .accessibilityValue(blockName(block))
            .disabled(isLocked)
        }
        .lockedTapTarget(isLocked) { onIntent(.lockedInputTapped) }
    }

    private func blockName(_ block: ChatInputBlock) -> String {
        let name = block.kind == .situation ? ChatText.situationLabel : ChatText.dialogueLabel
        return "\(name) \(draft.ordinals[block.id] ?? 0)"
    }

    /// "상황 1"처럼 종류와 순번입니다. 순번은 두 자리 폭을 미리 잡아 열 번째 칸에서 입력 시작 위치가 밀리지 않게 합니다.
    private func blockLabel(_ block: ChatInputBlock) -> some View {
        let name = block.kind == .situation ? ChatText.situationLabel : ChatText.dialogueLabel
        return ZStack(alignment: .leading) {
            Text(verbatim: "\(name) 00").hidden()
            Text(verbatim: blockName(block))
        }
        .manyakTextStyle(theme.typography.labelSmall)
        .accessibilityHidden(true)
    }

    private func blockBinding(_ id: Int) -> Binding<String> {
        Binding(
            get: { blockTexts[id] ?? draft.blocks.first { $0.id == id }?.text ?? "" },
            set: { text in
                blockTexts[id] = text
                onIntent(.editBlock(id: id, text: text))
            }
        )
    }

    /// 지우는 칸에 초점이 있으면 먼저 다음 칸, 없으면 이전 칸으로 옮깁니다. 마지막 칸이면 편집을 끝냅니다.
    private func remove(_ block: ChatInputBlock) {
        if focus == .block(block.id), let index = draft.blocks.firstIndex(where: { $0.id == block.id }) {
            let next = draft.blocks.indices.contains(index + 1) ? draft.blocks[index + 1] : nil
            let previous = index > 0 ? draft.blocks[index - 1] : nil
            focus = (next ?? previous).map { .block($0.id) }
        }
        onIntent(.removeBlock(id: block.id))
    }

    // MARK: 일반 입력

    private var plainComposer: some View {
        VStack(spacing: 0) {
            ComposerTextField(
                text: Binding(
                    get: { plainText },
                    set: { text in
                        plainText = text
                        onIntent(.editPlain(text))
                    }
                ),
                selection: $plainSelection,
                prompt: ChatText.plainPlaceholder,
                lineLimit: plainMaxLines,
                tint: theme.colors.text,
                isLocked: isLocked,
                focus: $focus,
                focusValue: .plain
            )
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.top, theme.spacing.controlVertical)
            .lockedTapTarget(isLocked) { onIntent(.lockedInputTapped) }
            toolbar
                .padding(theme.spacing.controlVertical)
        }
        .background(theme.colors.surfaceRaised, in: theme.shapes.card)
        .overlay {
            theme.shapes.card.strokeBorder(
                focus == .plain ? theme.colors.borderInput : theme.colors.border,
                lineWidth: theme.sizes.inputBorderWidth
            )
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter)
    }

    /// 일반 입력칸이 자랄 수 있는 줄 수입니다. 최대 높이를 본문 글자 한 줄 높이로 나눠 잡고 넘치면 칸 안에서 스크롤합니다.
    private var plainMaxLines: Int {
        max(1, Int(maxInputHeight / theme.typography.bodyMedium.lineHeight))
    }

    /// 선택한 글자를 `*...*`로 감쌉니다. 선택이 없으면 커서 자리에 빈 표기를 넣고 그 사이에 커서를 둡니다.
    private func insertSituation() {
        var range = plainText.endIndex..<plainText.endIndex
        // 선택 범위가 지금 글자 밖이면(바꾸기 전 글자 기준) 끝에 넣습니다.
        if case .selection(let selected) = plainSelection?.indices,
            selected.lowerBound >= plainText.startIndex, selected.upperBound <= plainText.endIndex
        {
            range = selected
        }
        let inserted = ChatEmphasisInsertion.wrap(plainText, range: range)
        plainText = inserted.text
        plainSelection = TextSelection(range: inserted.selection)
        onIntent(.editPlain(inserted.text))
        onIntent(.situationInserted)
    }

    // MARK: 툴바

    /// 칩과 전송 버튼입니다. 한 줄에 들어가지 않으면(큰 글자) 전송 버튼을 다음 줄 오른쪽으로 내립니다.
    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: theme.spacing.inline) {
                chips
                Spacer(minLength: theme.spacing.inline)
                sendButton
            }
            VStack(alignment: .trailing, spacing: theme.spacing.inline) {
                HStack(spacing: theme.spacing.inline) {
                    chips
                    Spacer(minLength: 0)
                }
                sendButton
            }
        }
    }

    @ViewBuilder
    private var chips: some View {
        ChatComposerChip(ChatText.addSituation) {
            switch draft.mode {
            case .block: onIntent(.addBlock(.situation))
            case .plain: insertSituation()
            }
        }
        .disabled(isLocked || (draft.mode == .block && !draft.canAddBlock))
        if draft.mode == .block {
            ChatComposerChip(ChatText.addDialogue) { onIntent(.addBlock(.dialogue)) }
                .disabled(isLocked || !draft.canAddBlock)
        }
    }

    private var sendButton: some View {
        ChatSendButton(
            kind: sendKind,
            isEnabled: !isLocked && (draft.hasInput || randomSendAvailability == true),
            action: onSend
        )
    }

    private var sendKind: ChatSendButton.Kind {
        if isLocked { return .spinner }
        // 추천이 켜져 있으면 추천이 없어도 아이콘을 바꾸지 않고 잠급니다. 아이콘이 오가면 무엇을 누르는지 읽히지 않습니다.
        if !draft.hasInput, randomSendAvailability != nil { return .random }
        return .send
    }
}

enum ChatComposerFocus: Hashable {
    case block(Int)
    case plain
}

/// 일반 입력의 상황 추가입니다.
enum ChatEmphasisInsertion {
    /// 감싼 글자와 표기 안쪽을 가리키는 선택 범위입니다.
    static func wrap(_ text: String, range: Range<String.Index>) -> (text: String, selection: Range<String.Index>) {
        let lower = text.unicodeScalars.distance(from: text.startIndex, to: range.lowerBound)
        let selected = String(text[range])
        let result = String(text[..<range.lowerBound]) + "*" + selected + "*" + String(text[range.upperBound...])
        let start = result.unicodeScalars.index(result.startIndex, offsetBy: lower + 1)
        let end = result.unicodeScalars.index(start, offsetBy: selected.unicodeScalars.count)
        return (result, start..<end)
    }
}

/// 입력칸입니다. 안내 문구는 큰 글자에서도 잘리지 않게 입력칸 뒤에 여러 줄로 따로 그립니다.
private struct ComposerTextField: View {
    @Environment(\.manyakTheme) private var theme

    @Binding var text: String
    var selection: Binding<TextSelection?>?
    let prompt: String
    let lineLimit: Int
    let tint: Color
    let isLocked: Bool
    let focus: FocusState<ChatComposerFocus?>.Binding
    let focusValue: ChatComposerFocus

    init(
        text: Binding<String>,
        selection: Binding<TextSelection?>? = nil,
        prompt: String,
        lineLimit: Int,
        tint: Color,
        isLocked: Bool,
        focus: FocusState<ChatComposerFocus?>.Binding,
        focusValue: ChatComposerFocus
    ) {
        _text = text
        self.selection = selection
        self.prompt = prompt
        self.lineLimit = lineLimit
        self.tint = tint
        self.isLocked = isLocked
        self.focus = focus
        self.focusValue = focusValue
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(prompt)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textDisabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            field
                .lineLimit(1...max(1, lineLimit))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(isLocked ? theme.colors.textDisabled : tint)
                .focused(focus, equals: focusValue)
                .disabled(isLocked)
                .accessibilityHint(prompt)
        }
        .contentShape(Rectangle())
        .onTapGesture { if !isLocked { focus.wrappedValue = focusValue } }
    }

    @ViewBuilder
    private var field: some View {
        if let selection {
            TextField("", text: $text, selection: selection, axis: .vertical)
        } else {
            TextField("", text: $text, axis: .vertical)
        }
    }
}

/// 상황 추가와 대사 추가입니다. 누르는 동안 입력칸의 초점과 키보드를 그대로 둡니다.
private struct ChatComposerChip: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let label: String
    let action: () -> Void

    init(_ label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .manyakTextStyle(theme.typography.labelSmall)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
                .padding(.horizontal, theme.spacing.component)
                .frame(minHeight: theme.sizes.controlSmall)
                .background(
                    isEnabled ? theme.colors.backgroundNeutral : theme.colors.backgroundDisabled,
                    in: theme.shapes.menuItem
                )
                .overlay { theme.shapes.menuItem.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
    }
}

/// 전송 버튼입니다. 입력이 있으면 위쪽 화살표, 비었으면 추천 무작위 전송, 생성 중이면 진행 표시입니다.
struct ChatSendButton: View {
    enum Kind: Equatable {
        case send
        case random
        case spinner
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let kind: Kind
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        // 아이콘이 글자를 따라 커진 만큼만 바탕을 넓혀 안쪽 여백을 유지합니다.
        let iconGrowth =
            theme.typography.bodyMedium.scaled(theme.sizes.iconSmall, for: dynamicTypeSize) - theme.sizes.iconSmall
        let side = theme.sizes.controlSmall + iconGrowth
        Button(action: action) {
            ZStack {
                switch kind {
                case .spinner:
                    ManyakProgressView(controlSize: .small, tint: \.textInverse)
                case .send, .random:
                    Image(kind == .send ? ManyakIcon.arrowUp : ManyakIcon.playFilled)
                        .resizable()
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                        .foregroundStyle(isEnabled ? theme.colors.textInverse : theme.colors.textDisabled)
                }
            }
            .frame(width: side, height: side)
            .background(
                isEnabled || kind == .spinner ? theme.colors.brand : theme.colors.backgroundDisabled,
                in: theme.shapes.menuItem
            )
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityName)
    }

    private var accessibilityName: String {
        switch kind {
        case .send: ChatText.send
        case .random: ChatText.sendRandom
        case .spinner: ChatText.receiving
        }
    }
}

extension View {
    /// 입력칸 상자입니다. 초점이 있으면 테두리를 진하게 합니다.
    fileprivate func composerField(isFocused: Bool) -> some View {
        modifier(ComposerField(isFocused: isFocused))
    }

    /// 잠긴 입력칸을 누르면 생성 중 안내를 띄우도록 위에 투명한 층을 둡니다.
    fileprivate func lockedTapTarget(_ isLocked: Bool, onTap: @escaping () -> Void) -> some View {
        overlay {
            if isLocked {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onTap)
            }
        }
    }
}

private struct ComposerField: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(maxWidth: .infinity, minHeight: theme.sizes.input, alignment: .leading)
            .background(theme.colors.surfaceRaised, in: theme.shapes.control)
            .overlay {
                theme.shapes.control.strokeBorder(
                    isFocused ? theme.colors.borderInput : theme.colors.border,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
    }
}
