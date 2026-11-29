import SwiftUI

extension EnvironmentValues {
    /// 외부 진입을 소비할 때마다 1씩 오르는 번호입니다. 메인 셸이 내립니다.
    @Entry public var manyakExternalEntryArrivals = 0
}

extension View {
    /// 외부 진입을 소비할 때 `action`을 부릅니다. 목적지를 여는 갱신과 같은 갱신에서 바뀐 값을 받으므로 화면이 쌓이는 것과
    /// 함께 불립니다. 시트, 알림창이나 전체 화면 덮개를 띄운 화면이 이탈 확인 없이 닫는 데 씁니다.
    /// 입력 저장 조건은 각 화면이 정합니다.
    public func manyakOnExternalEntry(perform action: @escaping () -> Void) -> some View {
        modifier(ExternalEntryObserver(action: action))
    }
}

private struct ExternalEntryObserver: ViewModifier {
    @Environment(\.manyakExternalEntryArrivals) private var arrivals

    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: arrivals) { action() }
    }
}
