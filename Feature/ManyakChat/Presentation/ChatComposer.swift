import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅방 아래의 입력 영역입니다. AI 채팅 앱처럼 둥근 입력 상자 하나에 입력과 도구 줄을 함께 담습니다.
///
/// 상자 위쪽은 블럭 입력이면 칸 목록, 일반 입력이면 입력칸입니다. 아래쪽 도구 줄은 두 모드가 같아서 왼쪽에 작성 버튼과
/// 설정, 오른쪽 끝에 비용과 전송을 둡니다(Android 배치). 입력 영역 바탕은 불투명이라 대화가 비쳐 보이지 않습니다.
///
/// 입력칸은 화면 안의 글자를 기준으로 그리고 바뀔 때마다 Store에 알립니다. Store가 내용을 통째로 바꾸면(`revision`)
/// 그때만 Store의 글자를 받아 한글 조합 중인 글자를 덮어쓰지 않습니다. 키보드의 줄바꿈은 줄바꿈이고 전송은 버튼으로만 합니다.
struct ChatComposer: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.chatTourTargets) private var tourTargets
    @State private var blockTexts: [Int: String] = [:]
    @State private var plainText = ""
    @State private var plainSelection: TextSelection?
    @State private var appliedRevision: Int?
    /// 블럭 목록 내용의 높이입니다. 최대 높이까지만 목록을 키우고 넘치면 목록 안에서 스크롤합니다.
    @State private var blockListHeight: CGFloat = 0
    /// 작성 칩 줄이 앞뒤로 더 밀 수 있는지입니다. 밀 수 있는 쪽 끝을 흐려 옆에 칩이 더 있음을 보입니다.
    @State private var chipEdges = ChipEdges()
    @FocusState private var focus: ChatComposerFocus?

    let draft: ChatComposerDraft
    let isLocked: Bool
    /// 입력이 비었을 때 보낼 추천이 있는지입니다. 추천이 꺼져 있으면 `nil`입니다.
    let randomSendAvailability: Bool?
    /// 전송 왼쪽 비용 버튼의 값입니다.
    let cost: ChatCostSummary
    /// 블럭 목록과 일반 입력칸의 최대 높이입니다. 넘으면 그 안에서 스크롤합니다.
    let maxInputHeight: CGFloat
    /// 늘 때마다 입력칸의 초점을 뺍니다.
    var endEditingRequest = 0
    /// 입력칸 초점이 생기거나 사라졌습니다.
    var onEditingChange: (Bool) -> Void = { _ in }
    let onIntent: (ChatComposerIntent) -> Void
    /// 작성 버튼 오른쪽의 설정 버튼입니다. 생성 중에도 엽니다.
    let onSettings: () -> Void
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch draft.mode {
            case .block: blockList
            case .plain: plainField
            }
            toolRow
        }
        .chatInputBox(isFocused: focus != nil)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.compact)
        // 대화가 입력 영역 뒤로 비치지 않게 화면 아래 끝까지 불투명한 바탕을 깝니다.
        .background(theme.colors.surface, ignoresSafeAreaEdges: .bottom)
        .onChange(of: endEditingRequest) { focus = nil }
        .onChange(of: focus != nil) { _, editing in onEditingChange(editing) }
        .onChange(of: draft.revision, initial: true) { _, revision in
            guard appliedRevision != revision else { return }
            appliedRevision = revision
            blockTexts = Dictionary(uniqueKeysWithValues: draft.blocks.map { ($0.id, $0.text) })
            replacePlainText(draft.plainText)
        }
        .onChange(of: draft.blocks.map(\.id)) { _, ids in
            // 지운 칸의 글자를 남기지 않습니다.
            blockTexts = blockTexts.filter { ids.contains($0.key) }
        }
        .onChange(of: isLocked) { _, locked in
            // 전송으로 잠기면 편집을 끝냅니다.
            if locked { focus = nil }
        }
        #if DEBUG
            // `-debugChatFocus YES`는 화면을 누를 도구 없이 키보드가 올라온 입력 영역을 캡처하도록 첫 입력칸에 초점을 줍니다.
            .task {
                guard UserDefaults.standard.bool(forKey: "debugChatFocus") else { return }
                try? await Task.sleep(for: .seconds(1))
                focus = draft.mode == .plain ? .plain : draft.blocks.first.map { .block($0.id) }
                // `-debugChatSituation <글자>`는 일반 입력에 그 글자를 넣고 가운데에 커서를 둔 뒤(빈 글자면 커서를
                // 두지 않음) 상황 추가를 누른 상태를 만듭니다.
                guard draft.mode == .plain, let sample = UserDefaults.standard.string(forKey: "debugChatSituation")
                else { return }
                plainText = sample
                onIntent(.editPlain(sample))
                try? await Task.sleep(for: .milliseconds(500))
                let middle = sample.index(sample.startIndex, offsetBy: sample.count / 2)
                if !sample.isEmpty { plainSelection = TextSelection(insertionPoint: middle) }
                try? await Task.sleep(for: .milliseconds(500))
                insertSituation()
            }
        #endif
    }

    // MARK: 블럭 입력

    /// 칸 목록입니다. 칸 사이는 구분선으로 나누고, 최대 높이를 넘으면 상자 안에서 스크롤합니다. 칸이 없으면 그리지 않습니다.
    @ViewBuilder
    private var blockList: some View {
        if !draft.blocks.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(draft.blocks) { block in
                            VStack(spacing: 0) {
                                if block.id != draft.blocks.first?.id {
                                    Divider().overlay(theme.colors.border)
                                }
                                blockRow(block)
                            }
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
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { blockListHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                // 스크롤 영역의 이상 높이는 최대 높이를 넘을 수 있어 잰 내용 높이로 직접 정합니다.
                .frame(height: min(blockListHeight, maxInputHeight))
                .onChange(of: draft.blocks.last?.id) { old, new in
                    // 새 칸이 생기면 목록 끝까지 따라 내려갑니다.
                    guard let new, let old, new > old else { return }
                    withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                        proxy.scrollTo(new, anchor: .bottom)
                    }
                }
            }
            Divider().overlay(theme.colors.border)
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
            .padding(.leading, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(maxWidth: .infinity, minHeight: theme.sizes.input, alignment: .leading)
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
            .padding(.trailing, theme.spacing.compact)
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

    /// 상자 위쪽의 입력칸입니다. 최대 높이까지 자라고 넘치면 칸 안에서 스크롤합니다.
    private var plainField: some View {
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
        .padding(.top, theme.spacing.component)
        .padding(.bottom, theme.spacing.inline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lockedTapTarget(isLocked) { onIntent(.lockedInputTapped) }
    }

    /// 입력칸 글자를 통째로 바꿉니다. 선택은 바꾸기 전 글자 기준이라 새 글자 끝으로 옮깁니다. 글자를 바꾸는 같은 갱신에
    /// 선택을 비우면(`nil`) 입력칸이 그 뒤 코드로 준 선택을 따르지 않아 상황 추가의 커서가 끝에 남습니다.
    private func replacePlainText(_ text: String) {
        plainText = text
        plainSelection = TextSelection(insertionPoint: text.endIndex)
    }

    /// 일반 입력칸이 자랄 수 있는 줄 수입니다. 최대 높이를 본문 글자 한 줄 높이로 나눠 잡고 넘치면 칸 안에서 스크롤합니다.
    private var plainMaxLines: Int {
        max(1, Int(maxInputHeight / theme.typography.bodyMedium.lineHeight))
    }

    /// 선택한 글자를 `*...*`로 감싸고 감싼 글자를 다시 선택합니다. 선택이 없으면 커서 자리에, 커서를 둔 적이 없으면
    /// 끝에 빈 표기를 넣고 그 사이에 커서를 둡니다. 초점이 없었으면 입력칸에 초점을 줘 바로 이어 쓰게 합니다.
    private func insertSituation() {
        let inserted = ChatEmphasisInsertion.wrap(plainText, selection: plainSelection)
        plainText = inserted.text
        focus = .plain
        onIntent(.editPlain(inserted.text))
        onIntent(.situationInserted)
        // 글자와 선택을 한 번에 바꾸면 입력칸이 새 글자를 받으며 커서를 끝으로 옮겨 선택이 먹지 않습니다.
        // 새 글자가 입력칸에 들어간 다음 차례에 선택을 줍니다.
        Task { @MainActor in
            guard plainText == inserted.text else { return }
            plainSelection = TextSelection(range: inserted.selection)
        }
    }

    // MARK: 도구 줄

    /// 상자 아래쪽 도구 줄입니다. 왼쪽 작성 버튼과 설정은 큰 글자에서 한 줄에 들어가지 않으면 옆으로 밀어 보고,
    /// 밀 수 있는 쪽 끝을 흐립니다. 비용과 전송은 오른쪽 끝에 고정합니다. 칩, 설정과 전송의 보이는 높이는 같고
    /// (기본 controlSmall, 큰 글자에서는 labelSmall 비율로 함께 커짐) 사이는 compact입니다.
    private var toolRow: some View {
        // 접근성 글자 크기에서는 비용과 전송이 줄을 다 차지하므로 칩 아래 오른쪽 줄로 내립니다.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        return layout {
            chipScroll
            HStack(spacing: theme.spacing.compact) {
                ChatCostButton(summary: cost)
                sendButton
            }
        }
        .padding(theme.spacing.compact)
    }

    /// 작성 칩과 설정 버튼의 가로 스크롤 줄입니다. 밀 수 있는 쪽 끝을 흐립니다.
    ///
    /// 큰 글자에서는 설정 버튼이 줄 밖으로 밀리므로 투어가 가리키는 버튼을 화면 안으로 옮깁니다.
    private var chipScroll: some View {
        ScrollViewReader { proxy in
            chipRow
                .onChange(of: tourTargets?.focused ?? []) { _, focused in
                    guard let target = focused.first else { return }
                    withAnimation { proxy.scrollTo(target) }
                }
        }
    }

    private var chipRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: theme.spacing.compact) { chips }
                // 넓힌 터치 영역이 스크롤 영역 밖으로 잘리지 않을 만큼 띄웁니다.
                .padding(.vertical, touchInset)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onScrollGeometryChange(for: ChipEdges.self) { geometry in
            ChipEdges(
                hasLeading: geometry.visibleRect.minX > 1,
                hasTrailing: geometry.visibleRect.maxX < geometry.contentSize.width - 1
            )
        } action: { _, edges in
            chipEdges = edges
        }
        .mask {
            // 가리개는 불투명도만 씁니다. 색은 아무 불투명 토큰이나 같습니다.
            let opaque = theme.colors.text
            HStack(spacing: 0) {
                LinearGradient(colors: [opaque.opacity(0), opaque], startPoint: .leading, endPoint: .trailing)
                    .frame(width: chipEdges.hasLeading ? theme.sizes.edgeFadeWidth : 0)
                opaque
                LinearGradient(colors: [opaque, opaque.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: chipEdges.hasTrailing ? theme.sizes.edgeFadeWidth : 0)
            }
        }
        .padding(.vertical, -touchInset)
    }

    /// 도구 줄 버튼의 터치 영역을 최소 터치 영역까지 넓히는 위아래 여백입니다.
    private var touchInset: CGFloat {
        max(0, (theme.sizes.minimumTouchTarget - theme.chatToolSide(dynamicTypeSize)) / 2)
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
        .chatTourTarget(.situation)
        .id(ChatTourTarget.situation)
        if draft.mode == .block {
            ChatComposerChip(ChatText.addDialogue) { onIntent(.addBlock(.dialogue)) }
                .disabled(isLocked || !draft.canAddBlock)
                .chatTourTarget(.dialogue)
                .id(ChatTourTarget.dialogue)
        }
        ChatSettingsButton(action: onSettings)
            .chatTourTarget(.settings)
            .id(ChatTourTarget.settings)
    }

    private var sendButton: some View {
        ChatSendButton(
            kind: sendKind,
            isEnabled: !isLocked && (draft.hasInput || randomSendAvailability == true),
            action: onSend
        )
        .chatTourTarget(.send)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
                .frame(minHeight: theme.chatToolSide(dynamicTypeSize))
                .background(theme.colors.backgroundNeutralRaised, in: theme.shapes.pill)
        }
        .buttonStyle(.manyakPressable(theme.shapes.pill))
    }
}

/// 채팅 설정을 여는 톱니 버튼입니다. 작성 버튼과 같은 바탕과 높이의 원이고 생성 중에도 누를 수 있습니다.
private struct ChatSettingsButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let action: () -> Void

    var body: some View {
        let side = theme.chatToolSide(dynamicTypeSize)
        Button(action: action) {
            Image(ManyakIcon.gear)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.labelSmall)
                .foregroundStyle(theme.colors.text)
                .frame(width: side, height: side)
                .background(theme.colors.backgroundNeutralRaised, in: Circle())
        }
        .buttonStyle(.manyakPressable(Circle()))
        .accessibilityLabel(ChatText.settingsOpen)
    }
}

/// 전송 버튼입니다. 입력이 있으면 위쪽 화살표, 비었으면 추천 무작위 전송, 생성 중이면 진행 표시입니다.
///
/// 보낼 수 있으면 brand 원, 아니면 비활성 바탕의 원이고 작성 버튼과 높이가 같습니다.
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
        let side = theme.chatToolSide(dynamicTypeSize)
        Button(action: action) {
            ZStack {
                switch kind {
                case .spinner:
                    ManyakProgressView(controlSize: .small, tint: \.textSubtle)
                case .send, .random:
                    Image(kind == .send ? ManyakIcon.arrowUp : ManyakIcon.playFilled)
                        .resizable()
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.labelSmall)
                        .foregroundStyle(isEnabled ? theme.colors.textInverse : theme.colors.textDisabled)
                }
            }
            .frame(width: side, height: side)
            .background(isEnabled ? theme.colors.brand : theme.colors.backgroundDisabled, in: Circle())
        }
        .buttonStyle(.manyakPressable(Circle()))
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

private struct ChipEdges: Equatable {
    var hasLeading = false
    var hasTrailing = false
}

extension ManyakTheme {
    /// 도구 줄 버튼(작성 칩, 설정, 전송)의 보이는 높이입니다. 기본은 controlSmall이고 큰 글자에서는 칩 글자(labelSmall)가
    /// 커진 비율만큼 셋이 함께 커집니다.
    fileprivate func chatToolSide(_ size: DynamicTypeSize) -> CGFloat {
        typography.labelSmall.scaled(sizes.controlSmall, for: size)
    }
}

extension View {
    /// 입력 상자의 바탕과 테두리입니다. 다른 화면의 입력칸처럼 불투명한 바탕에 얇은 테두리이고 초점이 있으면 테두리가
    /// 진해집니다. 입력 영역과 입력 수정 편집기가 함께 씁니다.
    func chatInputBox(isFocused: Bool) -> some View {
        modifier(ChatInputBox(isFocused: isFocused))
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

private struct ChatInputBox: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .background(theme.colors.surfaceRaised, in: theme.shapes.textArea)
            .clipShape(theme.shapes.textArea)
            .overlay {
                theme.shapes.textArea.strokeBorder(
                    isFocused ? theme.colors.borderInput : theme.colors.borderInputSubtle,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
    }
}
