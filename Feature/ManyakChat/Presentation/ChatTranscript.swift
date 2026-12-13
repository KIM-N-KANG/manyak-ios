import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 대화 영역입니다. AI 생성 안내, 프롤로그, 턴 순서로 그립니다.
///
/// 턴이 있으면 끝에서, 없으면 프롤로그에서 시작합니다. 새 턴을 보내면 사용자 입력을 맨 위에 붙이고 그 아래를 비워 두며,
/// 응답이 붙어도 따라 내려가지 않습니다. 사용자가 옮긴 위치는 생성이 끝난 뒤에도 그대로 둡니다.
struct ChatTranscript: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [ChatTranscriptItem]
    /// 맨 위에 붙일 진행 항목입니다. 생성이 시작되면 생기고 끝나면 사라집니다.
    let anchor: ChatTranscriptAnchor?
    /// 마지막 생성이 응답을 확정했습니다. 아니면 비워 둔 공간을 받칠 응답이 없습니다.
    var keepsSpaceAfterGeneration = true
    /// 생성 중입니다. 추천과 턴 아래 버튼을 누르지 못하게 합니다.
    var isLocked = false
    /// 포크 버튼을 잠급니다. 생성 중이거나 포크 요청 중이거나 방을 바꾸는 중입니다.
    var isForkLocked = false
    /// 다시 생성 버튼을 둘 턴입니다.
    var regenerableTurnId: Int64?
    /// 고치는 턴과 고치던 입력입니다. 편집기 항목은 `items`의 `editor`입니다.
    var editing: ChatTurnEditing?
    /// 늘 때마다 편집기의 초점을 뺍니다.
    var endEditingRequest = 0
    var onEditorFocusChange: (Bool) -> Void = { _ in }
    /// 다시 생성, 입력 수정, 편집기와 포크 조작입니다.
    var onTurn: (ChatTurnIntent) -> Void = { _ in }
    /// 본문 이미지를 눌렀습니다. 인물 이미지인지 함께 넘깁니다.
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void
    var onSuggestion: (ChatSuggestionIntent) -> Void = { _ in }
    /// 버튼과 이미지가 받지 않은 탭입니다. 키보드를 닫습니다.
    var onEmptyTap: () -> Void = {}
    /// 방에 들어온 뒤 입력 영역의 글이나 칸을 바꿨습니다. 그 전에는 보이는 높이가 바뀌어도 입력 영역이 자란 것이 아닙니다.
    var hasEditedComposer = false

    @State private var position = ScrollPosition(idType: String.self)
    @State private var pad = ChatAnchorPad()
    @State private var memory = ScrollMemory()
    /// 맨 아래로 이동 버튼을 보입니다.
    @State private var showsScrollToBottom = false
    @State private var listIdentity = 0
    /// 그려진 항목의 높이입니다. 앵커 항목부터 끝까지의 높이를 셉니다.
    @State private var rowHeights: [String: CGFloat] = [:]
    /// 키보드 애니메이션이 끝난 뒤 스크롤 영역 크기가 마저 바뀌는 데 걸리는 여유이자, 보이는 높이 변화 뒤 키보드 알림을
    /// 기다리는 한도입니다.
    private static let keyboardSettleSeconds = 0.2

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                LazyVStack(spacing: 0) {
                    let dimmed = dimmedItemIds
                    ForEach(items) { item in
                        row(item)
                            // 고치는 턴의 응답과 그 뒤 턴, 추천은 흐리게 보입니다.
                            .opacity(dimmed.contains(item.id) ? theme.sizes.chatEditingDimmedOpacity : 1)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { rowHeights[item.id] = $0 }
                    }
                }
                .id(listIdentity)
                // 지연 목록 안에 두면 그리기 전 높이를 다른 항목의 평균으로 짐작해, 맨 아래로 맞춘 자리가 끝을 지나쳐 화면이 비었습니다.
                Color.clear.frame(height: padHeight).accessibilityHidden(true)
            }
        }
        // 헤더의 가장자리 흐림은 막대 아래까지 내려옵니다. 맨 위에 붙인 사용자 입력이 흐려지지 않게 그만큼 띄웁니다.
        .contentMargins(.top, theme.spacing.section, for: .scrollContent)
        .scrollPosition($position)
        // 메시지 앱처럼 대화를 끌어 내리면 키보드가 손가락을 따라 내려갑니다.
        .scrollDismissesKeyboard(.interactively)
        // 위의 헤더처럼 입력 영역 뒤로 지나가는 본문을 시스템 가장자리 효과로 흐립니다.
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .contentShape(Rectangle())
        .onTapGesture(perform: onEmptyTap)
        .onScrollGeometryChange(for: ChatScrollFrame.self, of: ChatScrollFrame.init) { old, new in
            scrolled(from: old, to: new)
        }
        .onScrollPhaseChange { _, phase in
            // 사용자가 직접 끌어 고른 위치는 이번 생성이 끝날 때까지 앵커로 되돌리지 않습니다.
            if phase == .interacting { memory.followsAnchor = false }
            // 손을 뗀 뒤 키보드가 마저 내려가는 동안도 끌던 중으로 봐 본문이 튀지 않게 합니다.
            if phase == .interacting {
                memory.isInteracting = true
            } else if phase == .idle {
                memory.isInteracting = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) {
            keyboardWillMove(duration: ($0.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0)
        }
        .onChange(of: anchor, initial: true) { _, anchor in anchorChanged(to: anchor) }
        .onChange(of: pad.anchoredItem.map(tailHeight(from:))) { _, height in
            guard let height, let anchored = pad.anchoredItem else { return }
            let before = pad.height
            pad.fit(visibleHeight: memory.frame?.visibleHeight ?? 0, tailHeight: height)
            // 앵커 항목이 줄어 빈 공간이 늘었으면 끝에 걸려 있던 앵커를 다시 맨 위로 올립니다.
            if pad.height > before { reanchor(anchored) }
        }
        .onChange(of: editorItemId) { _, item in
            // 편집기를 열면 끝에 붙여 두던 것을 풀고 편집기가 보이게 합니다. 키보드가 올라오면 다시 그 위로 맞춥니다.
            memory.editorReveal?.cancel()
            memory.openEditor = item
            guard let item else {
                // 편집기를 닫으면 같은 턴을 다시 열 때 초점을 다시 줍니다.
                memory.focusedEditor = nil
                memory.editorFrame = nil
                memory.editorClosedAt = .now
                return
            }
            memory.isPinnedToEnd = false
            // 바로 옮기면 지연 목록이 아직 재지 않은 편집기 높이를 짐작해 대화가 두 번 튀었습니다. 편집기가 초점을 받아
            // 키보드가 올라오면 그때 맞추고, 키보드가 오지 않으면(하드웨어 키보드) 자리를 잡은 뒤 맞춥니다.
            let opened = Date.now
            let motion = Animation.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
            revealEditorLater(item, after: Self.keyboardSettleSeconds * 2, animation: reduceMotion ? nil : motion) {
                memory.keyboardMovingUntil < opened
            }
        }
        .onDisappear { memory.editorReveal?.cancel() }
        .onChange(of: dynamicTypeSize) {
            // 끝에 있던 대화는 글자 크기가 바뀌면 지연 목록이 보이는 자리의 항목을 그리지 않은 채 멈춰 비어, 목록을 새로 만들고 끝에 다시 붙입니다.
            // 입력을 바꿨거나 손으로 옮긴 위치는 고정이 곧 풀려 새 목록이 중간에 멈추고, 편집기는 초점을 잃고, 생성 중은 앵커가 정하므로 둡니다.
            let atEnd = memory.isPinnedToEnd || memory.frame?.hasContentBelow(pad: padHeight) == false
            guard atEnd, !hasEditedComposer, !position.isPositionedByUser else { return }
            guard anchor == nil, editorItemId == nil else { return }
            memory.isPinnedToEnd = true
            listIdentity += 1
        }
        .onChange(of: items.map(\.id)) { _, ids in
            // 사라진 항목의 높이를 지워 같은 ID로 다시 생기는 진행 블록이 지난 높이를 쓰지 않게 합니다.
            rowHeights = rowHeights.filter { ids.contains($0.key) }
        }
        .overlay { ChatEdgeVeil() }
        .overlay(alignment: .bottom) { scrollToBottomButton }
        // 턴이 있으면 끝에서, 없으면 맨 위 프롤로그에서 엽니다. 진행 중 생성이 있으면 앵커가 위치를 다시 정합니다.
        // 끝은 내용 높이가 아니라 마지막 항목의 ID로 잡습니다. 지연 목록은 그리지 않은 항목 높이를 짐작으로 잡아, 짐작한
        // 끝으로 옮기면 그려진 항목이 하나도 없는 자리에 멈춰 대화가 빈 화면으로 남았습니다.
        .onAppear {
            guard !memory.hasSettled else { return }
            memory.hasSettled = true
            memory.isPinnedToEnd = anchor == nil && hasTurns
            if memory.isPinnedToEnd {
                showsScrollToBottom = false
                scrollToEnd()
            }
        }
    }

    /// 편집기 항목입니다. 키보드가 바뀌면 이 항목 전체가 키보드 위에 보이게 스크롤합니다.
    private var editorItemId: String? {
        items.first { if case .editor = $0 { true } else { false } }?.id
    }

    private var dimmedItemIds: Set<String> {
        guard let start = items.firstIndex(where: { if case .editor = $0 { true } else { false } }) else { return [] }
        return Set(items[(start + 1)...].map(\.id))
    }

    private var hasTurns: Bool {
        items.contains { if case .turn = $0 { true } else { false } }
    }

    /// 대화 끝 빈 공간의 실제 높이입니다. 앵커가 없을 때도 기본 여백은 남깁니다.
    private var padHeight: CGFloat {
        max(theme.spacing.screenBottom, pad.height)
    }

    /// 앵커 항목부터 끝까지의 높이입니다. 아직 그려지지 않은 항목은 0으로 셉니다.
    private func tailHeight(from item: String) -> CGFloat {
        guard let start = items.firstIndex(where: { $0.id == item }) else { return 0 }
        return items[start...].reduce(0) { $0 + (rowHeights[$1.id] ?? 0) }
    }

    private func anchorChanged(to anchor: ChatTranscriptAnchor?) {
        guard let anchor else {
            memory.anchor = nil
            pad.release(keepsSpace: keepsSpaceAfterGeneration)
            return
        }
        // 앞 생성이 끝나자마자 같은 항목으로 다음 생성을 이어받으면 항목은 같고 순번만 바뀝니다.
        guard anchor != memory.anchor else { return }
        let item = anchor.item
        memory.anchor = anchor
        memory.hasSettled = true
        memory.isPinnedToEnd = false
        memory.followsAnchor = true
        // 재생성은 확정 턴과 같은 ID라 지난 응답 높이가 남아 있습니다. 새로 잴 때까지 한 화면을 깝니다.
        if let start = items.firstIndex(where: { $0.id == item }) {
            for tail in items[start...] { rowHeights[tail.id] = nil }
        }
        pad.anchor(item, visibleHeight: memory.frame?.visibleHeight ?? 0, tailHeight: 0)
        reanchor(item)
    }

    /// 깐 빈 공간이 그려진 뒤에 올려야 끝에 걸리지 않고 맨 위까지 올라갑니다.
    private func reanchor(_ item: String) {
        guard memory.followsAnchor else { return }
        Task {
            await Task.yield()
            guard pad.anchoredItem == item else { return }
            position.scrollTo(id: item, anchor: .top)
        }
    }

    private func scrolled(from old: ChatScrollFrame, to new: ChatScrollFrame) {
        let isFirst = memory.frame == nil
        memory.frame = new
        // 빈 공간 아래로 내릴 수 있어도 본문이 없으면 버튼을 보이지 않습니다. 그래야 응답이 자란 다음 화면에서야
        // 빈 공간이 줄어드는 사이에 버튼이 깜빡이지 않습니다. 끝에 붙여 두는 동안의 높이 짐작도 버튼에 넣지 않습니다.
        if !memory.isPinnedToEnd || position.isPositionedByUser { updateScrollToBottom(new) }
        if isFirst, let anchored = pad.anchoredItem {
            // 보이는 높이를 알기 전에 앵커를 잡았으면 이제 맞춥니다.
            pad.fit(visibleHeight: new.visibleHeight, tailHeight: tailHeight(from: anchored))
            reanchor(anchored)
            return
        }
        guard memory.hasSettled else { return }
        let visibleChanged = abs(old.visibleHeight - new.visibleHeight) > 0.5
        if visibleChanged, memory.isPinnedToEnd, !hasEditedComposer, !position.isPositionedByUser {
            // 입력 영역을 고치기 전의 높이 변화는 막대와 입력 영역이 처음 자리 잡거나 키보드가 열리는 것이라 끝에 붙여 둡니다.
            // 보던 자리를 그대로 두면 지연 목록이 짐작한 높이를 고치는 사이 그려진 항목이 없는 자리에 남습니다.
            scrollToEnd()
            return
        }
        if visibleChanged, !memory.isKeyboardMoving {
            // 입력 영역이나 헤더 높이가 바뀌었습니다. 보던 본문을 밀어 올리지 않고 입력 영역이 그 위를 덮습니다. 끝에 붙어
            // 있었어도 같고, 그 뒤로는 끝에 붙여 두지 않습니다. 키보드였다면 바로 뒤에 오는 알림이 키보드 보정으로 바꿉니다.
            memory.unexplainedChange = UnexplainedChange(frame: old, at: .now, wasPinned: memory.isPinnedToEnd)
            memory.isPinnedToEnd = false
            // 끝에 붙여 두는 동안은 버튼을 갱신하지 않았으므로 고정을 푼 이 프레임에서 아래 본문을 알립니다.
            updateScrollToBottom(new)
            if let anchored = pad.anchoredItem {
                pad.fit(visibleHeight: new.visibleHeight, tailHeight: tailHeight(from: anchored))
            }
            return
        }
        if memory.isPinnedToEnd {
            // 지연 목록은 그려 보기 전 항목 높이를 짐작으로 잡아, 큰 글자에서는 실제 높이를 잴 때마다 끝이 멀어집니다.
            // 사용자가 처음 움직일 때까지 끝에 붙여 둡니다.
            if position.isPositionedByUser {
                memory.isPinnedToEnd = false
            } else if new.hasContentBelow(pad: padHeight) {
                alignToEndAfterLayout()
                return
            }
        }
        if visibleChanged {
            keyboardMoved(from: old, to: new)
            return
        }
        pad.reclaim(visiblePadHeight: new.visiblePadHeight(pad: padHeight))
    }

    /// 키보드가 움직이기 시작합니다. 시스템이 키보드 자리를 먼저 반영해 보이는 높이가 이 알림보다 먼저 바뀌므로, 방금 입력
    /// 영역 변화로 보고 넘긴 변화가 있으면 키보드 보정으로 다시 처리합니다.
    private func keyboardWillMove(duration: Double) {
        memory.keyboardMovingUntil = .now + duration + Self.keyboardSettleSeconds
        guard let change = memory.unexplainedChange, let new = memory.frame else { return }
        memory.unexplainedChange = nil
        guard Date.now.timeIntervalSince(change.at) < Self.keyboardSettleSeconds else { return }
        // 대화를 끌어 키보드를 내리는 중이면 손가락이 정한 위치를 두고 끝으로 되돌리지 않습니다.
        let staysPinned = change.wasPinned && !memory.isInteracting && !position.isPositionedByUser
        memory.isPinnedToEnd = staysPinned
        if staysPinned, new.hasContentBelow(pad: padHeight) {
            scrollToEnd()
        } else {
            keyboardMoved(from: change.frame, to: new)
        }
    }

    /// 키보드가 열리거나 닫혀 보이는 높이가 바뀌었습니다. 읽던 줄(보이는 영역 아래 끝)을 그대로 둡니다.
    private func keyboardMoved(from old: ChatScrollFrame, to new: ChatScrollFrame) {
        if let anchored = pad.anchoredItem {
            pad.fit(visibleHeight: new.visibleHeight, tailHeight: tailHeight(from: anchored))
        }
        if let editor = editorItemId, memory.isEditorFocused {
            // 고치는 동안은 읽던 줄 대신 편집기 전체(입력칸과 버튼 행)가 키보드 위에 보이게 합니다.
            guard !memory.isInteracting else { return }
            revealEditor(editor, in: new)
            // 아래 입력 영역을 숨긴 채 키보드가 오르면 시스템이 초점 입력칸만 보이게 다시 옮겨 버튼 행이 키보드에
            // 가렸습니다. 키보드가 멈춘 뒤 다시 확인해 버튼 행까지 보이게 합니다.
            revealEditorLater(editor, after: max(0, memory.keyboardMovingUntil.timeIntervalSinceNow)) {
                memory.isEditorFocused && !memory.isInteracting
            }
        } else if let anchored = pad.anchoredItem, memory.followsAnchor {
            reanchor(anchored)
        } else if !memory.isInteracting, !closedEditorRecently {
            // 끌어서 키보드를 내리는 동안에는 본문이 손가락을 따라가야 해서 위치를 옮기지 않습니다. 편집기를 닫으며
            // 내려가는 키보드도 고치던 턴을 그 자리에 두려고 옮기지 않습니다.
            position.scrollTo(y: new.scrollYKeepingBottom(after: old))
        }
    }

    private var closedEditorRecently: Bool {
        Date.now.timeIntervalSince(memory.editorClosedAt) <= Self.keyboardSettleSeconds
    }

    /// `seconds` 뒤 편집기가 아직 열려 있고 `condition`이 맞으면 `revealEditor`를 부릅니다. 앞서 걸어 둔 확인은 취소합니다.
    private func revealEditorLater(
        _ editor: String,
        after seconds: Double,
        animation: Animation? = nil,
        condition: @escaping () -> Bool
    ) {
        memory.editorReveal?.cancel()
        memory.editorReveal = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, memory.openEditor == editor, condition(), let frame = memory.frame else { return }
            withAnimation(animation) { revealEditor(editor, in: frame) }
        }
    }

    /// 편집기가 보이는 영역 밖으로 나갔을 때만 나간 쪽 끝에 맞춰 옮깁니다. 자리를 아직 재지 못했으면 아래 끝에 맞춥니다.
    /// 스크롤 영역 좌표는 위 여백 아래가 0이라 보이는 영역은 0부터 보이는 높이까지입니다.
    private func revealEditor(_ editor: String, in frame: ChatScrollFrame) {
        guard let rect = memory.editorFrame else {
            position.scrollTo(id: editor, anchor: .bottom)
            return
        }
        if rect.maxY > frame.visibleHeight + 0.5 {
            position.scrollTo(id: editor, anchor: .bottom)
        } else if rect.minY < -0.5 {
            position.scrollTo(id: editor, anchor: .top)
        }
    }

    /// 마지막 항목의 아래 끝을 보이는 영역 아래 끝에 둡니다. 끝 빈 공간이 아니라 마지막 항목을 고르는 이유는 지연 목록이
    /// 고른 항목만 실제 자리에 그리고 그 위 항목은 짐작한 높이로 두기 때문입니다. 빈 공간을 고르면 그 위가 빈 채로 남았고,
    /// 끝 빈 공간은 아래로 남아 입력 영역 뒤에 놓입니다.
    private func scrollToEnd() {
        guard let last = items.last?.id else { return }
        position.scrollTo(id: last, anchor: .bottom)
    }

    /// 끝에 붙여 둔 대화를 이번 배치가 끝난 뒤 마지막 항목 아래 끝으로 옮깁니다. 높이가 바뀐 콜백에서 바로 옮기면 지연 목록이
    /// 옮긴 자리에서 높이를 다시 짐작해, 한 배치가 두 위치를 끝없이 오가며 화면이 멈췄습니다.
    private func alignToEndAfterLayout() {
        guard memory.endAlignment == nil else { return }
        memory.endAlignment = Task {
            memory.endAlignment = nil
            guard memory.isPinnedToEnd, !position.isPositionedByUser, let frame = memory.frame else { return }
            guard frame.hasContentBelow(pad: padHeight) else { return }
            // 마지막 항목 ID로 옮기면 막대가 위 여백을 늘린 뒤 시스템이 그 ID를 짐작한 자리로 되돌립니다.
            position.scrollTo(y: frame.scrollYAtEnd(pad: padHeight))
        }
    }

    private func updateScrollToBottom(_ frame: ChatScrollFrame) {
        let showsButton = frame.hasContentBelow(pad: padHeight)
        if showsScrollToBottom != showsButton { showsScrollToBottom = showsButton }
    }

    private var scrollToBottomButton: some View {
        Group {
            // 고치는 동안은 편집기가 키보드 바로 위에 서므로 버튼이 편집기 버튼 행을 가리지 않게 숨깁니다.
            if showsScrollToBottom, editorItemId == nil {
                Button {
                    // 사용자가 고른 위치라 키보드가 바뀌어도 앵커로 되돌리지 않습니다.
                    memory.followsAnchor = false
                    withAnimation(
                        reduceMotion ? nil : .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
                    ) {
                        scrollToEnd()
                    }
                } label: {
                    Image(ManyakIcon.angleDown)
                        .resizable()
                        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                        .foregroundStyle(theme.colors.text)
                        // 보이는 원은 기본 글자 크기의 도구 줄 버튼과 같은 크기이고 터치 영역만 44pt로 넓힙니다.
                        .frame(width: theme.sizes.controlSmall, height: theme.sizes.controlSmall)
                        // 유리는 뒤가 어두우면 스스로 다크 모양으로 바뀝니다. 화면 바탕색을 깔아 뒤 내용과 상관없이 같은 모양으로 둡니다.
                        // 유리 안쪽 내용으로 깔아야 누르는 동안 유리가 커질 때 바탕색 원도 함께 커집니다.
                        .background(theme.colors.surface, in: Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                        .frame(width: theme.sizes.minimumTouchTarget, height: theme.sizes.minimumTouchTarget)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ChatText.scrollToBottom)
                // 넓힌 터치 영역만큼 빼서 보이는 원을 입력 영역 위 끝에서 component만큼 띄웁니다.
                .padding(
                    .bottom,
                    theme.spacing.component - (theme.sizes.minimumTouchTarget - theme.sizes.controlSmall) / 2
                )
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(
            showsScrollToBottom
                ? .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
                : .easeIn(duration: Double(theme.motion.elementExitMillis) / 1000),
            value: showsScrollToBottom
        )
    }

    @ViewBuilder
    private func response(_ turn: ChatTurn) -> some View {
        // 응답이 없는 턴은 포크할 것이 없고 마지막 턴이어도 다시 생성할 응답이 없습니다.
        if !turn.aiOutput.isBlank {
            ChatAIOutput(content: turn.aiOutput, endingName: turn.reachedEnding, onOpenImage: onOpenImage)
            ChatTurnActionRow(
                isLocked: isLocked,
                isForkLocked: isForkLocked,
                onRegenerate: turn.id == regenerableTurnId ? { onTurn(.regenerate(turnId: turn.id)) } : nil,
                onFork: { onTurn(.fork(turnId: turn.id)) }
            )
        }
    }

    @ViewBuilder
    private func row(_ item: ChatTranscriptItem) -> some View {
        switch item {
        case .aiNotice:
            Text(ChatText.aiNotice)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, theme.spacing.gutter)
        case .prologue(let prologue):
            ChatAIOutput(content: prologue, endingName: nil, onOpenImage: onOpenImage)
        case .turn(let turn):
            // 비어 있는 입력이나 응답은 빈 밴드와 여백을 남기지 않도록 그리지 않습니다.
            VStack(spacing: 0) {
                if !turn.userInput.isBlank {
                    ChatUserBand(text: turn.userInput, isEditLocked: isLocked) { onTurn(.edit(turnId: turn.id)) }
                }
                response(turn)
            }
        case .editor(let turn):
            ChatTurnEditor(
                turnId: turn.id,
                original: turn.userInput,
                draft: editing?.draft ?? turn.userInput,
                isLocked: isLocked,
                focusesOnAppear: memory.focusedEditor != turn.id,
                endEditingRequest: endEditingRequest,
                onFocusChange: { focused in
                    if focused { memory.focusedEditor = turn.id }
                    memory.isEditorFocused = focused
                    onEditorFocusChange(focused)
                },
                onIntent: onTurn
            )
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .scrollView)
            } action: { frame in
                memory.editorFrame = frame
            }
        case .response(let turn):
            response(turn)
        case .generation(let generation):
            ChatGenerationBlock(generation: generation, onOpenImage: onOpenImage)
        case .regenerating(let turn, let generation):
            VStack(spacing: 0) {
                if !turn.userInput.isBlank { ChatUserBand(text: turn.userInput) }
                ChatGenerationBlock(generation: generation, onOpenImage: onOpenImage)
            }
        case .suggestions(let suggestions, let progress):
            ChatSuggestionArea(suggestions: suggestions, progress: progress, isLocked: isLocked, onIntent: onSuggestion)
        }
    }
}

/// 사용자 입력입니다. 말풍선이 아니라 화면 폭을 다 쓰는 밴드이며 AI 응답과는 바탕으로만 가릅니다.
///
/// 본문 아래 오른쪽에 입력 수정 버튼을 둡니다. 응답을 만드는 동안에도 잠긴 버튼으로 두어, 응답이 끝나 버튼이 눌릴 수 있게
/// 되어도 밴드 높이와 아래 응답의 자리가 바뀌지 않습니다.
struct ChatUserBand: View {
    @Environment(\.manyakTheme) private var theme

    let text: String
    var isEditLocked = true
    var onEdit: () -> Void = {}

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                .foregroundStyle(theme.colors.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.spacing.gutter)
            // 버튼은 본문 여백보다 안쪽이라 글리프가 아니라 눌리는 원이 오른쪽 끝에 섭니다.
            ChatEditButton(isLocked: isEditLocked, action: onEdit)
                .padding(.trailing, theme.spacing.component)
                .padding(.top, theme.spacing.passage)
        }
        .padding(.vertical, theme.spacing.passage)
        .background(theme.colors.backgroundNeutral)
    }
}

/// 프롤로그, AI 응답과 만들고 있는 응답입니다. 바탕 없이 본문과 이미지 조각을 그립니다.
///
/// 만들고 있는 응답도 같은 조각과 간격으로 그려 응답이 끝나 확정 본문으로 바뀌어도 자리가 움직이지 않습니다.
struct ChatAIOutput: View {
    @Environment(\.manyakTheme) private var theme

    let segments: [ManyakPassageSegment]
    let endingName: String?
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void

    init(
        segments: [ManyakPassageSegment],
        endingName: String?,
        onOpenImage: @escaping (URL, _ isCharacter: Bool) -> Void
    ) {
        self.segments = segments
        self.endingName = endingName
        self.onOpenImage = onOpenImage
    }

    /// 서버는 AI 본문 앞뒤 줄바꿈을 다듬지 않고 저장합니다. 진행 중 조각처럼 앞뒤 줄바꿈을 버려 확정될 때 블록 높이가 바뀌지 않게 합니다.
    init(content: String, endingName: String?, onOpenImage: @escaping (URL, _ isCharacter: Bool) -> Void) {
        self.init(
            segments: ManyakPassage.segments(content.trimmingCharacters(in: .newlines)),
            endingName: endingName,
            onOpenImage: onOpenImage
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let endingName {
                // 배지는 본문의 머리표지라 첫 조각과의 간격을 문단 간격보다 좁게 둡니다.
                ChatEndingBadge(name: endingName)
                    .padding(.bottom, theme.spacing.controlVertical)
            }
            passage
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
    }

    private var passage: some View {
        VStack(alignment: .leading, spacing: theme.spacing.passage) {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                switch segment {
                case .text(let text):
                    ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                        .foregroundStyle(theme.colors.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .characterImage(let name, let url):
                    ManyakCharacterImage(name: name, imageURL: url) { onOpenImage($0, true) }
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                case .sceneImage(let url):
                    ManyakCharacterImage(name: nil, imageURL: url) { onOpenImage($0, false) }
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                }
            }
        }
    }
}

/// AI 응답 아래 왼쪽의 버튼 행입니다. 마지막 턴의 다시 생성, 여기서 새 채팅 순입니다.
///
/// 왼쪽 여백은 본문 여백보다 안쪽이라 글리프가 아니라 눌리는 원이 본문 옆에 섭니다.
/// 아래 여백은 뒤따르는 추천 영역의 위 여백과 합쳐 응답과 추천 사이를 엽니다.
struct ChatTurnActionRow: View {
    @Environment(\.manyakTheme) private var theme

    let isLocked: Bool
    let isForkLocked: Bool
    /// 마지막 턴에만 있습니다.
    let onRegenerate: (() -> Void)?
    let onFork: () -> Void

    var body: some View {
        // 버튼이 늘어도 44pt 터치 영역끼리 겹치지 않게 보이는 크기와의 차이만큼 띄웁니다.
        HStack(spacing: theme.sizes.minimumTouchTarget - theme.sizes.controlSmall) {
            if let onRegenerate {
                button(.refresh, ChatText.regenerate, action: onRegenerate)
                    .disabled(isLocked)
            }
            button(.split, ChatText.fork, action: onFork)
                .disabled(isForkLocked)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, theme.spacing.component)
        .padding(.bottom, theme.spacing.passage)
    }

    private func button(_ icon: ManyakIcon, _ name: String, action: @escaping () -> Void) -> some View {
        ManyakIconButton(
            icon,
            accessibilityName: name,
            size: theme.sizes.controlSmall,
            iconSize: theme.sizes.iconSmall,
            scaledLike: theme.typography.bodyReading,
            tint: \.textSubtle,
            action: action
        )
    }
}
