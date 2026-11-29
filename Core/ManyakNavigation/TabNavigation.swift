/// 메인 셸의 선택 탭과 탭마다 쌓인 화면입니다. 앱 타깃의 라우터만 이 값을 바꿉니다.
///
/// 프로세스 종료 뒤 스택을 복원하지 않으므로 저장 형식으로 직렬화하지 않습니다.
public struct TabNavigation: Equatable, Sendable {
    public var selectedTab: MainTab
    private var stacks: [MainTab: [Route]] = [:]

    public init(selectedTab: MainTab = .home) {
        self.selectedTab = selectedTab
    }

    public func stack(for tab: MainTab) -> [Route] {
        stacks[tab] ?? []
    }

    /// 시스템 뒤로 버튼과 밀어 뒤로가기가 줄인 스택을 그대로 받습니다.
    public mutating func setStack(_ stack: [Route], for tab: MainTab) {
        stacks[tab] = stack.isEmpty ? nil : stack
    }

    /// 선택한 탭이 루트일 때만 하단 탭이 보입니다.
    public var showsTabBar: Bool {
        MainTab.showsTabBar(over: stack(for: selectedTab))
    }
}
