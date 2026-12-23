/// 메인 셸의 선택 탭과 탭마다 쌓인 화면입니다. 앱 타깃의 라우터만 이 값을 바꿉니다.
///
/// 프로세스 종료 뒤 스택을 복원하지 않으므로 저장 형식으로 직렬화하지 않습니다.
public struct TabNavigation: Equatable, Sendable {
    public var selectedTab: MainTab {
        didSet {
            if selectedTab != oldValue, stack(for: selectedTab).isEmpty {
                rootEntries[selectedTab, default: 0] += 1
            }
        }
    }
    private var stacks: [MainTab: [Route]] = [:]
    private var rootEntries: [MainTab: Int] = [:]
    private var rootReturns: [MainTab: Int] = [:]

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

    /// 다른 탭에서 화면이 쌓이지 않은 `tab`으로 들어온 횟수입니다. 탭 바 선택과 앱의 탭 전환을 모두 셉니다.
    ///
    /// 탐색 탭은 이 값이 바뀔 때만 새로 섞습니다. 상세를 쌓은 채 돌아오면 세지 않아 보던 순서와 위치가 남습니다.
    public func rootEntryCount(for tab: MainTab) -> Int {
        rootEntries[tab] ?? 0
    }

    /// 흐름 종료(`tab`의 루트로 돌아감)와 외부 진입의 탭 목적지(스택을 그대로 둔 채 그 탭을 고름)를 센 횟수입니다.
    /// 탭 바 선택은 세지 않습니다.
    ///
    /// 제작 탭은 이 값이 바뀌면 보이는지와 관계없이 목록을 바로 다시 읽습니다.
    public func rootReturnCount(for tab: MainTab) -> Int {
        rootReturns[tab] ?? 0
    }

    /// 선택한 탭이 루트일 때만 하단 탭이 보입니다.
    public var showsTabBar: Bool {
        MainTab.showsTabBar(over: stack(for: selectedTab))
    }

    /// `tab`의 스택 위에 차례로 쌓습니다. 목적지(`routes`의 마지막)가 이미 스택 맨 위이면 쌓지 않고,
    /// 쌓는 도중 맨 위와 같은 화면은 건너뜁니다. 공지 목록이 맨 위일 때 공지 상세 진입은 상세만 더합니다.
    ///
    /// 기능 화면의 이동은 그 화면이 놓인 탭에 쌓아, 비동기 이동 사이에 사용자가 탭을 옮겨도 다른 탭에 쌓이지 않게 합니다.
    public mutating func push(_ routes: [Route], in tab: MainTab) {
        var stack = stack(for: tab)
        guard let destination = routes.last, stack.last != destination else { return }
        for route in routes where stack.last != route {
            stack.append(route)
        }
        setStack(stack, for: tab)
    }

    /// `tab`의 맨 위 화면을 `route`로 바꿉니다. 간편 제작의 키워드에서 스토리라인으로 넘어갈 때 씁니다.
    /// 스택이 비어 있으면 쌓기만 합니다.
    public mutating func replaceTop(with route: Route, in tab: MainTab) {
        var stack = stack(for: tab)
        if !stack.isEmpty { stack.removeLast() }
        if stack.last != route { stack.append(route) }
        setStack(stack, for: tab)
    }

    /// `tab`에 쌓인 `route`를 같은 자리에서 `newRoute`로 바꿉니다. 그 위에 쌓인 화면은 그대로 둡니다.
    ///
    /// 서버 응답을 기다린 뒤 바꿀 때 씁니다. 그 사이 사용자가 `route`를 떠났으면 바꾸지 않아, 보고 있는 다른 화면이
    /// 대신 바뀌지 않습니다.
    public mutating func replace(_ route: Route, with newRoute: Route, in tab: MainTab) {
        var stack = stack(for: tab)
        guard let index = stack.lastIndex(of: route) else { return }
        stack[index] = newRoute
        setStack(stack, for: tab)
    }

    /// `tab`에서 한 화면 돌아갑니다. 탭 루트에서는 변화가 없습니다.
    public mutating func pop(in tab: MainTab) {
        var stack = stack(for: tab)
        guard !stack.isEmpty else { return }
        stack.removeLast()
        setStack(stack, for: tab)
    }

    /// `tab`에 쌓인 `route` 하나를 뺍니다. 그 위에 쌓인 화면은 그대로 둡니다.
    ///
    /// 서버 응답을 기다린 뒤 닫을 때 씁니다. 그 사이 외부 진입이 위에 화면을 쌓았거나 `route`를 떠났어도 보고 있는
    /// 다른 화면이 대신 닫히지 않습니다.
    public mutating func remove(_ route: Route, in tab: MainTab) {
        var stack = stack(for: tab)
        guard let index = stack.lastIndex(of: route) else { return }
        stack.remove(at: index)
        setStack(stack, for: tab)
    }

    /// 탭 바에서 탭을 고릅니다. 이미 선택한 탭을 다시 누르면 그 탭 스택을 루트로 되돌립니다.
    ///
    /// 하위 화면에서는 탭 바가 보이지 않아 다시 누르기는 보통 탭 루트에서만 일어나고 변화가 없습니다.
    /// `keepsStack`이 참이면 화면이 이탈 확인을 기다리는 중이라 스택을 되돌리지 않습니다.
    public mutating func select(_ tab: MainTab, keepsStack: Bool = false) {
        if tab == selectedTab {
            if !keepsStack { setStack([], for: tab) }
        } else {
            selectedTab = tab
        }
    }

    /// 앱이 탭을 바꿉니다. 떠난 탭과 고른 탭의 스택은 그대로 둡니다.
    public mutating func switchTab(to tab: MainTab) {
        selectedTab = tab
    }

    /// 삭제나 제작 종료처럼 흐름을 마치고 목적 탭의 루트로 갑니다.
    ///
    /// 흐름이 놓인 탭(`flowTab`)에서는 `flowStart`부터 위의 화면만 걷어내고 그 아래 화면은 남깁니다. 비동기 저장 사이에
    /// 앱이 탭을 바꿔도 흐름이 놓인 탭에서 찾습니다. 목적 탭은 루트로 둡니다.
    public mutating func returnToRoot(of tab: MainTab, removingFrom flowStart: Route, in flowTab: MainTab) {
        let current = stack(for: flowTab)
        if let start = current.firstIndex(of: flowStart) {
            setStack(Array(current[..<start]), for: flowTab)
        }
        setStack([], for: tab)
        selectedTab = tab
        rootReturns[tab, default: 0] += 1
    }

    /// 외부 진입의 목적지를 엽니다. 탭 목적지는 그 탭을 고르고 스택은 그대로 둡니다. 화면 목적지는 지금 선택한 탭의
    /// 스택 위에 쌓고 탭을 바꾸지 않습니다. 어느 경우에도 쌓여 있던 화면은 걷지 않습니다.
    public mutating func open(_ destination: EntryDestination) {
        switch destination {
        case .tab(let tab):
            selectedTab = tab
            rootReturns[tab, default: 0] += 1
        case .stack(let routes):
            push(routes, in: selectedTab)
        }
    }
}
