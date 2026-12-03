import SwiftUI

extension View {
    /// 탭 루트 내비게이션 바의 오른쪽 버튼 줄입니다. `trailing`(알림 버튼)은 모든 탭에서 맨 오른쪽 같은 자리에 있고,
    /// `accessory`(탭 전용 버튼)는 그 왼쪽에 떨어진 바탕으로 둡니다.
    ///
    /// 탭 전용 버튼은 탭에 들어올 때마다 막대가 나타난 뒤 알림 버튼에서 갈라져 나옵니다. 알림함으로 들어갈 때 모두 읽음이
    /// 알림 버튼에서 갈라져 나오는 것과 같은 움직임입니다. 탭을 떠나면 바로 빠지고, 하위 화면에서 루트로 돌아올 때는
    /// 이미 있어 다시 나타나지 않습니다.
    ///
    /// - Parameters:
    ///   - isSelected: 탭 바에서 지금 고른 탭인지입니다.
    ///   - showsAccessory: 탭 안 상태로 탭 전용 버튼을 숨길 때 `false`입니다. 탭에 머무는 동안 바뀌면 같은 움직임으로 들고 납니다.
    public func manyakTabRootTrailingBar<Accessory: View, Trailing: View>(
        isSelected: Bool,
        showsAccessory: Bool = true,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        modifier(
            TabRootTrailingBar(
                isSelected: isSelected,
                showsAccessory: showsAccessory,
                accessory: accessory(),
                trailing: trailing()
            )
        )
    }
}

private struct TabRootTrailingBar<Accessory: View, Trailing: View>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    /// 탭에 들어와 막대가 다 나타났는지입니다. 그 전에 넣은 항목은 막대와 함께 나타나 알림 버튼에서 갈라지지 않습니다.
    @State private var hasEntered = false
    @State private var showsItem = false

    let isSelected: Bool
    let showsAccessory: Bool
    let accessory: Accessory
    let trailing: Trailing

    func body(content: Content) -> some View {
        content
            .toolbar {
                if showsItem {
                    ToolbarItem(placement: .topBarTrailing) {
                        accessory
                    }
                    // 종이 탭마다 같은 바탕으로 남도록 탭 전용 버튼의 바탕을 나눕니다.
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    trailing
                }
            }
            // 기다리는 동안 바뀐 상태를 놓치지 않도록 작업은 들어온 때만 정하고 보일지는 아래에서 최신 값으로 맞춥니다.
            .task(id: isSelected) {
                guard isSelected, !hasEntered else { return }
                try? await Task.sleep(for: .milliseconds(theme.motion.toolbarAccessoryDelayMillis))
                guard !Task.isCancelled else { return }
                hasEntered = true
            }
            .onChange(of: isSelected) { _, selected in
                if !selected { (hasEntered, showsItem) = (false, false) }
            }
            .onChange(of: hasEntered && showsAccessory, initial: true) { _, shows in
                guard shows != showsItem else { return }
                withAnimation(theme.motion.toolbarItemMorph) { showsItem = shows }
            }
    }
}
