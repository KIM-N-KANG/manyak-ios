import SwiftUI

/// 이름 칸과 성별 칸을 3:2 폭으로 나눈 한 줄입니다. 두 칸은 줄에서 가장 높은 칸의 높이에 맞춥니다.
/// 스토리 제작의 인물과 페르소나 폼이 함께 씁니다.
public struct ManyakNameGenderRow: Layout {
    let spacing: CGFloat
    private let weights: [CGFloat] = [3, 2]

    public init(spacing: CGFloat) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = columnWidths(proposal.width, subviews: subviews)
        let height =
            zip(subviews, widths).map { subview, width in
                subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            }.max() ?? 0
        return CGSize(width: widths.reduce(spacing * CGFloat(max(widths.count - 1, 0)), +), height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, columnWidths(bounds.width, subviews: subviews)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + spacing
        }
    }

    /// 폭 제안이 없으면(이상 크기를 물을 때) 칸마다 자기 이상 폭을 씁니다.
    private func columnWidths(_ total: CGFloat?, subviews: Subviews) -> [CGFloat] {
        guard let total, total.isFinite else { return subviews.map { $0.sizeThatFits(.unspecified).width } }
        let used = weights.prefix(subviews.count)
        let sum = used.reduce(0, +)
        let available = max(total - spacing * CGFloat(max(subviews.count - 1, 0)), 0)
        return used.map { available * $0 / sum }
    }
}
