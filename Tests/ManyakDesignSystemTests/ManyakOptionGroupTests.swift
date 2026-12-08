import Testing

@testable import ManyakDesignSystem

@Suite("옵션 시트 묶음 상자")
struct ManyakOptionGroupTests {
    @Test("같이 쓰는 관리 묶음의 제목은 관리이고 제목이 같은 묶음은 같은 묶음이다")
    func manageGroup() {
        #expect(ManyakOptionGroup.manage.title == "관리")
        #expect(ManyakOptionGroup("관리") == .manage)
        #expect(ManyakOptionGroup("채팅") != .manage)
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
