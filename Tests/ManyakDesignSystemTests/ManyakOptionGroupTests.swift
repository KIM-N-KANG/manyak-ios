import Testing

@testable import ManyakDesignSystem

@Suite("옵션 시트 묶음 상자")
struct ManyakOptionGroupTests {
    @Test("묶음을 주지 않으면 파괴 항목은 caution, 나머지는 standard다")
    func defaultGroup() {
        #expect(ManyakOption(1, label: "수정", icon: .edit).group == .standard)
        #expect(ManyakOption(2, label: "삭제", icon: .delete, isDestructive: true).group == .caution)
        #expect(ManyakOption(3, label: "신고", icon: .alertTriangle, group: .caution).group == .caution)
    }

    @Test(
        "이어진 같은 묶음끼리만 한 상자에 담고 순서는 그대로 둔다",
        arguments: [
            ([], [[]]),
            (["a"], [["a"]]),
            (["a", "a", "b"], [["a", "a"], ["b"]]),
            (["a", "b", "a"], [["a"], ["b"], ["a"]]),
        ] as [([String], [[String]])]
    )
    func runs(keys: [String], expected: [[String]]) {
        let runs = keys.manyakGroupedRuns { $0 }
        #expect(runs == expected.filter { !$0.isEmpty })
    }
}
