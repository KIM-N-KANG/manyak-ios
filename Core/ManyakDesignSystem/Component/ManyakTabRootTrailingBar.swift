import SwiftUI

extension View {
    /// 탭 루트 내비게이션 바의 오른쪽 버튼 줄입니다. `trailing`(알림 버튼)은 모든 탭에서 맨 오른쪽 같은 자리에 있고,
    /// 탭 전용 버튼은 그 왼쪽에 떨어진 바탕으로 둡니다.
    ///
    /// 탭에 들어오면 막대는 떠난 탭이 보이던 탭 전용 버튼(`carried`)을 그대로 보인 채 나타나고, 곧 이 탭의 버튼으로
    /// 바뀝니다. 탐색의 검색이 제작의 만들기로 늘어나는 것처럼 같은 자리의 바탕이 서로 변형되어, 알림함으로 들어갈 때
    /// 막대 버튼이 바뀌는 움직임과 같아집니다. 한쪽에만 버튼이 있으면 알림 버튼에서 갈라지거나 그리로 합쳐집니다.
    ///
    /// - Parameters:
    ///   - isSelected: 탭 바에서 지금 고른 탭인지입니다.
    ///   - accessory: 이 탭의 탭 전용 버튼입니다. 없거나 탭 안 상태로 숨기면 `nil`이고, 탭에 머무는 동안 바뀌면 같은
    ///     움직임으로 들고 납니다.
    ///   - carried: 떠난 탭의 막대에 보이던 탭 전용 버튼입니다.
    ///   - onDisplay: 고른 탭인 동안 막대에 보이는 탭 전용 버튼이 바뀌면 부릅니다. 다음 탭의 `carried`로 넘깁니다.
    ///   - content: 탭 전용 버튼 값으로 버튼을 그립니다.
    public func manyakTabRootTrailingBar<Item: Hashable, Accessory: View, Trailing: View>(
        isSelected: Bool,
        accessory: Item?,
        carried: Item?,
        onDisplay: @escaping (Item?) -> Void = { _ in },
        @ViewBuilder content: @escaping (Item) -> Accessory,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(
            TabRootTrailingBar(
                isSelected: isSelected,
                accessory: accessory,
                carried: carried,
                onDisplay: onDisplay,
                content: content,
                trailing: trailing()
            )
        )
    }
}

private struct TabRootTrailingBar<Item: Hashable, Accessory: View, Trailing: View>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    /// 들어온 뒤 이 탭의 버튼으로 바꿨는지입니다. 바꾸기 전에는 떠난 탭의 버튼을 그립니다.
    @State private var hasSettled = false
    @State private var settled: Item?

    let isSelected: Bool
    let accessory: Item?
    let carried: Item?
    let onDisplay: (Item?) -> Void
    let content: (Item) -> Accessory
    let trailing: Trailing

    private var displayed: Item? {
        hasSettled ? settled : carried
    }

    func body(content: Content) -> some View {
        content
            .toolbar {
                if let displayed {
                    // 버튼마다 항목을 나누지 않고 한 항목의 내용만 바꿔야 바탕이 사라졌다 나타나지 않고 늘어나며 바뀝니다.
                    ToolbarItem(placement: .topBarTrailing) {
                        self.content(displayed)
                    }
                    // 종이 탭마다 같은 바탕으로 남도록 탭 전용 버튼의 바탕을 나눕니다.
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    trailing
                }
            }
            .task(id: isSelected) {
                guard isSelected, !hasSettled else { return }
                // 탭이 막 나타난 막대를 바로 바꾸면 제목까지 막대 전체가 다시 나타나므로 막대가 자리 잡기를 기다립니다.
                try? await Task.sleep(for: .milliseconds(theme.motion.toolbarAccessoryDelayMillis))
                guard !Task.isCancelled else { return }
                withAnimation(theme.motion.toolbarItemMorph) { hasSettled = true }
            }
            .onChange(of: isSelected) { _, selected in
                if !selected { hasSettled = false }
            }
            .onChange(of: isSelected ? displayed : nil, initial: true) { _, shown in
                guard isSelected else { return }
                // 숨은 탭의 막대는 바뀐 버튼을 미리 들고 있어야 합니다. 변형 애니메이션을 함께 넘기면 숨은 막대가 그
                // 애니메이션을 미뤄 두었다가 탭에 들어올 때 재생합니다.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { onDisplay(shown) }
            }
            // 기다리는 작업이 쥔 값은 낡으므로 지금 값은 여기서만 받습니다.
            .onChange(of: accessory, initial: true) { _, next in
                guard hasSettled else {
                    settled = next
                    return
                }
                withAnimation(theme.motion.toolbarItemMorph) { settled = next }
            }
    }
}
