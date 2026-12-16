import ManyakDesignSystem
import Observation
import SwiftUI

/// 투어가 가리키는 입력 영역 버튼의 화면 좌표입니다. 채팅방이 하나 만들어 입력 영역과 투어 덮개에 함께 넘깁니다.
///
/// 덮개는 내비게이션 바까지 덮으려고 채팅방 위의 전체 화면 표시로 그리므로 두 화면이 창 좌표로 자리를 주고받습니다.
@MainActor
@Observable
final class ChatTourTargets {
    var frames: [ChatTourTarget: CGRect] = [:]
    /// 지금 스텝이 가리키는 대상입니다. 가로로 밀리는 도구 줄이 이 대상을 화면 안으로 옮깁니다.
    var focused: [ChatTourTarget] = []
}

extension EnvironmentValues {
    @Entry var chatTourTargets: ChatTourTargets?
}

extension View {
    /// 이 버튼의 창 좌표를 투어에 알립니다. 사라지면 지워 없는 대상의 스텝을 건너뛰게 합니다.
    func chatTourTarget(_ target: ChatTourTarget) -> some View {
        modifier(ChatTourTargetReporter(target: target))
    }
}

private struct ChatTourTargetReporter: ViewModifier {
    @Environment(\.chatTourTargets) private var targets

    let target: ChatTourTarget

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                targets?.frames[target] = $0
            }
            .onDisappear { targets?.frames[target] = nil }
    }
}

extension View {
    /// 투어가 열려 있는 동안 채팅방을 투어 덮개로 덮습니다.
    func chatTourCover(
        _ state: ChatRoomState,
        targets: ChatTourTargets,
        onIntent: @escaping (ChatTourIntent) -> Void
    ) -> some View {
        modifier(
            ChatTourCover(
                tour: state.tour,
                isUndecided: state.isTourUndecided,
                targets: targets,
                onIntent: onIntent
            )
        )
    }
}

private struct ChatTourCover: ViewModifier {
    /// Store의 투어를 따라가되 덮개가 시트처럼 올라오지 않게 모션 없이 바꿉니다.
    @State private var isPresented = false
    /// 덮개가 화면에 있습니다. 다 내려간 뒤 거짓이 됩니다.
    @State private var isOnScreen = false

    let tour: ChatTourState?
    let isUndecided: Bool
    let targets: ChatTourTargets
    let onIntent: (ChatTourIntent) -> Void

    func body(content: Content) -> some View {
        content
            // 덮개는 내비게이션 바와 상태 바까지 덮어야 해서 화면 안 덮개가 아니라 전체 화면 표시로 그립니다. 뒤 화면은 터치와
            // VoiceOver에서 빠집니다.
            .onChange(of: tour != nil, initial: true) { _, isOpen in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { isPresented = isOpen }
            }
            .fullScreenCover(
                isPresented: Binding(get: { isPresented }, set: { _ in }),
                onDismiss: { isOnScreen = false },
                content: {
                    Group {
                        if let tour {
                            ChatTourOverlay(tour: tour, targets: targets, onIntent: onIntent)
                        }
                    }
                    .presentationBackground(.clear)
                    .onAppear { isOnScreen = true }
                }
            )
            // 가입하고 바로 온 첫 채팅방에서는 투어가 셸의 가입 결과 안내와 겹칩니다.
            .manyakHoldsShellNotices(isUndecided || tour != nil || isOnScreen)
    }
}

/// 첫 채팅 투어의 덮개입니다. 대상 버튼 자리를 뚫은 딤과 설명 카드이고 모든 터치를 받아 뒤 화면을 막습니다.
///
/// 지금 스텝은 Store가 갖고, 대상이 화면에 있는 스텝을 고르는 일은 자리를 아는 이 화면이 합니다. 대상이 없거나 화면 밖인
/// 스텝은 건너뛰고 남은 스텝이 없으면 완료로 닫습니다.
struct ChatTourOverlay: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 덮개가 덮는 창의 크기입니다. 대상이 화면 밖인지 가릅니다.
    @State private var window: CGRect = .zero
    @State private var isDimmed = false

    let tour: ChatTourState
    let targets: ChatTourTargets
    let onIntent: (ChatTourIntent) -> Void

    var body: some View {
        let highlight = tour.current.flatMap(highlight(for:))
        ZStack {
            dim(highlight)
            if let current = tour.current, let highlight {
                GeometryReader { proxy in
                    card(step: current, highlight: highlight, in: proxy)
                }
            }
        }
        .accessibilityAction(.escape) { onIntent(.skip) }
        .onChange(of: tour.current, initial: true) { _, current in
            targets.focused = current.map { tour.steps[$0].targets } ?? []
        }
        .onDisappear { targets.focused = [] }
        .task(id: window) {
            // 창 크기를 잰 뒤 첫 스텝을 고릅니다. 같은 방에서 다시 그려도 이미 고른 스텝은 그대로 둡니다.
            guard tour.current == nil, window != .zero else { return }
            advance(from: 0)
            withAnimation(reduceMotion ? nil : enterAnimation) { isDimmed = true }
        }
        #if DEBUG
            // `-debugChatTourStep <순번>`은 누르기 없이 그 스텝까지 다음을 눌러 스텝마다 캡처합니다.
            .task(id: tour.current) {
                let target = UserDefaults.standard.integer(forKey: "debugChatTourStep")
                guard let current = tour.current, current < target else { return }
                try? await Task.sleep(for: .milliseconds(500))
                advance(from: current + 1)
            }
        #endif
    }

    private var enterAnimation: Animation {
        .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
    }

    /// 대상 버튼을 dense만큼 넓힌 자리입니다. 여러 버튼이면 함께 감쌉니다. 창 좌표입니다.
    private func highlight(for step: Int) -> CGRect? {
        guard tour.steps.indices.contains(step) else { return nil }
        let frames = tour.steps[step].targets.compactMap { targets.frames[$0] }
        guard let first = frames.first else { return nil }
        let union = frames.dropFirst().reduce(first) { $0.union($1) }
        return union.insetBy(dx: -theme.spacing.dense, dy: -theme.spacing.dense)
    }

    private func isVisible(_ step: Int) -> Bool {
        guard let rect = highlight(for: step) else { return false }
        return rect.minY < window.maxY && rect.maxY > window.minY
    }

    private func nextVisible(from step: Int) -> Int? {
        (step..<max(step, tour.steps.count)).first(where: isVisible)
    }

    private func advance(from step: Int) {
        if let next = nextVisible(from: step) {
            onIntent(.show(step: next))
        } else {
            onIntent(.complete)
        }
    }

    // MARK: 딤

    /// 창 전체를 덮는 딤입니다. 구멍은 스텝이 바뀌면 다음 대상으로 옮겨 갑니다. 구멍 안을 눌러도 아무 일이 없습니다.
    private func dim(_ highlight: CGRect?) -> some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let hole = (highlight ?? .zero).offsetBy(dx: -frame.minX, dy: -frame.minY)
            ChatTourDim(hole: hole, cornerRadius: theme.shapes.control.cornerSize.width)
                .fill(theme.colors.tourScrim, style: FillStyle(eoFill: true))
                .animation(reduceMotion ? nil : enterAnimation, value: hole)
        }
        .opacity(isDimmed ? 1 : 0)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {}
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            window = $0
        }
        .accessibilityHidden(true)
    }

    // MARK: 카드

    /// 카드는 안전 영역 안에 둡니다. 기본은 강조 아래이고 아래 공간이 모자라면 위입니다. 가로는 강조 가운데이고 화면 끝에
    /// 걸리면 강조의 그쪽 변에 맞춥니다.
    private func card(step: Int, highlight global: CGRect, in proxy: GeometryProxy) -> some View {
        let frame = proxy.frame(in: .global)
        let highlight = global.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let size = proxy.size
        let gap = theme.spacing.component
        let gutter = theme.spacing.gutter
        let width = min(theme.sizes.tourCardWidth, size.width - gutter * 2)
        let spaceBelow = size.height - highlight.maxY - gap * 2
        let spaceAbove = highlight.minY - gap * 2
        let below = spaceBelow >= spaceAbove
        var x = highlight.midX - width / 2
        if x < gutter {
            x = max(0, min(highlight.minX, gutter))
        } else if x + width > size.width - gutter {
            x = max(0, min(highlight.maxX - width, size.width - width))
        }
        return ChatTourCard(
            step: tour.steps[step],
            number: step,
            count: tour.steps.count,
            hasNext: nextVisible(from: step + 1) != nil,
            onSkip: { onIntent(.skip) },
            onNext: { advance(from: step + 1) }
        )
        .id(step)
        .frame(width: width)
        .frame(maxHeight: max(below ? spaceBelow : spaceAbove, theme.sizes.minimumTouchTarget))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, x)
        .padding(below ? .top : .bottom, below ? highlight.maxY + gap : size.height - highlight.minY + gap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: below ? .topLeading : .bottomLeading)
    }
}

/// 창 전체에서 강조 자리를 둥글게 뺀 모양입니다. 강조 자리가 바뀌면 구멍이 옮겨 가도록 자리를 애니메이션합니다.
private struct ChatTourDim: Shape {
    var hole: CGRect
    let cornerRadius: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(hole.minX, hole.minY), AnimatablePair(hole.width, hole.height)) }
        set {
            hole = CGRect(
                x: newValue.first.first,
                y: newValue.first.second,
                width: newValue.second.first,
                height: newValue.second.second
            )
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if !hole.isEmpty {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        }
        return path
    }
}

/// 투어의 설명 카드입니다. 제목과 설명, 아래 줄의 스텝 점, 건너뛰기와 다음(마지막이면 완료)입니다.
/// 스텝마다 새로 만들어 아래에서 올라오며 나타납니다.
private struct ChatTourCard: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @AccessibilityFocusState private var isTitleFocused: Bool

    let step: ChatTourStep
    let number: Int
    let count: Int
    let hasNext: Bool
    let onSkip: () -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            ViewThatFits(in: .vertical) {
                message
                // 큰 글자에서 남은 높이를 넘으면 설명을 스크롤로 보이고, 더 있다는 것을 막대로 한 번 알립니다.
                ScrollView { message }
                    .scrollIndicatorsFlash(onAppear: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: theme.spacing.inline) {
                    dots
                    Spacer(minLength: theme.spacing.compact)
                    HStack(spacing: theme.spacing.inline) { buttons }
                }
                VStack(alignment: .trailing, spacing: theme.spacing.compact) {
                    dots.frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: theme.spacing.inline) { buttons }
                }
                VStack(alignment: .trailing, spacing: theme.spacing.compact) {
                    dots.frame(maxWidth: .infinity, alignment: .leading)
                    buttons
                }
            }
        }
        .padding(theme.spacing.gutter)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ChatText.tourLabel)
        .opacity(isShown ? 1 : 0)
        .offset(y: isShown || reduceMotion ? 0 : theme.spacing.compact)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                isShown = true
            }
            isTitleFocused = true
        }
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(ChatText.tourTitle(step))
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
            Text(ChatText.tourDescription(step))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dots: some View {
        HStack(spacing: theme.spacing.inline) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == number ? theme.colors.textSubtle : theme.colors.border)
                    .frame(width: theme.sizes.tourStepDot, height: theme.sizes.tourStepDot)
            }
        }
        .accessibilityHidden(true)
    }

    /// 건너뛰기는 바탕 없는 글자 버튼, 다음과 완료는 작은 주 버튼입니다. 둘 다 터치 영역은 44pt입니다.
    /// 줄을 바꾸지 않아 폭이 모자라면 위의 `ViewThatFits`가 다음 배치로 넘어갑니다.
    @ViewBuilder
    private var buttons: some View {
        Button(action: onSkip) {
            Text(ChatText.tourSkip)
                .manyakTextStyle(theme.typography.labelSmall)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(theme.colors.text)
                .padding(.horizontal, theme.spacing.component)
                .frame(minHeight: theme.sizes.controlSmall)
                .manyakMinimumTouchTarget()
        }
        .buttonStyle(.borderless)
        ManyakButton(hasNext ? ChatText.tourNext : ChatText.tourDone, controlSize: .small, action: onNext)
            .fixedSize()
    }
}
