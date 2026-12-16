import SwiftUI

extension EnvironmentValues {
    /// 메인 셸이 내립니다. 화면이 시트나 덮개를 쓰는 동안 셸이 자기 안내를 띄우지 않게 합니다.
    @Entry public var manyakShellNoticeHoldReporter: ManyakShellNoticeHoldReporter?
}

/// 셸의 안내를 미룰 화면을 셸에 알리는 통로입니다. 같은 화면은 같은 `id`로 켜고 끕니다.
public struct ManyakShellNoticeHoldReporter: Sendable {
    private let report: @MainActor @Sendable (_ id: UUID, _ isHeld: Bool) -> Void

    public init(_ report: @escaping @MainActor @Sendable (_ id: UUID, _ isHeld: Bool) -> Void) {
        self.report = report
    }

    @MainActor
    func callAsFunction(_ id: UUID, _ isHeld: Bool) {
        report(id, isHeld)
    }
}

extension View {
    /// 이 화면이 저절로 시트나 덮개를 띄우려는 때부터 다 내려갈 때까지 셸의 안내(처리 결과와 재질문 알림창)를 미룹니다.
    ///
    /// 셸과 화면이 같은 때 하나씩 띄우면 시스템이 둘 다 걷고 표시 상태만 켜진 채 남아, 안내는 사라지고 화면의 버튼은 다시
    /// 눌러도 시트를 열지 못합니다. 화면이 사라지면 저절로 풉니다.
    public func manyakHoldsShellNotices(_ isHeld: Bool) -> some View {
        modifier(ShellNoticeHold(isHeld: isHeld))
    }
}

private struct ShellNoticeHold: ViewModifier {
    @Environment(\.manyakShellNoticeHoldReporter) private var reporter
    @State private var id = UUID()

    let isHeld: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: isHeld, initial: true) { _, isHeld in
                reporter?(id, isHeld)
            }
            // 위에 쌓인 화면이 닫혀 다시 보일 때도 지금 상태를 알립니다.
            .onAppear { reporter?(id, isHeld) }
            .onDisappear { reporter?(id, false) }
    }
}
