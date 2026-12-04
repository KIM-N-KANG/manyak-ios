import ManyakDesignSystem
import SwiftUI

/// 접는 반복 항목 하나입니다. 머리 줄 아래 내용을 제자리에서 잘라 여닫고 흐리게 넣고 뺍니다.
///
/// 내용이 위로 밀려 올라가며 머리 줄과 위 내용에 겹치지 않도록 내용 칸을 자르고, 옮기지 않고 투명도만 바꿉니다.
/// 아래 항목이 함께 움직이도록 항목들을 담은 쪽이 `collapsibleItemsAnimation(_:)`을 붙입니다.
struct CollapsibleItem<Content: View>: View {
    let title: String
    let count: String
    let isExpanded: Bool
    let onToggle: () -> Void
    /// 지울 수 없는 항목이면 `nil`입니다.
    let onDelete: (() -> Void)?
    var isDeleteEnabled = true
    /// 머리 줄 띠를 놓인 폭 밖으로 좌우 이만큼 늘립니다.
    var headerBleed: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CollapsibleItemHeader(
                title: title,
                count: count,
                isExpanded: isExpanded,
                onToggle: onToggle,
                onDelete: onDelete,
                isDeleteEnabled: isDeleteEnabled
            )
            .padding(.horizontal, -headerBleed)
            VStack(alignment: .leading, spacing: 0) {
                if isExpanded {
                    content.transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
    }
}

extension View {
    /// 접는 반복 항목들을 담은 쪽에 붙입니다. 접힘이 바뀌면 여닫는 항목과 그 아래 항목, 추가 버튼이 같은 움직임으로
    /// 자리를 옮깁니다. 상태는 Store가 나중에 바꾸므로 보내는 쪽의 `withAnimation`이 닿지 않습니다.
    /// `collapsed`는 화면에 접혀 보이는 상태를 줍니다. 탭 전환처럼 항목 밖의 변화까지 움직이지 않게 목록에만 붙입니다.
    func collapsibleItemsAnimation(_ collapsed: some Equatable) -> some View {
        modifier(CollapsibleItemsAnimation(collapsed: collapsed))
    }
}

private struct CollapsibleItemsAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    let collapsed: Value

    func body(content: Content) -> some View {
        content.animation(theme.motion.expand, value: collapsed)
    }
}

/// 접는 반복 항목(주변 인물, 시작 설정, 사건)의 회색 머리 줄입니다. 간편 제작과 일반 제작이 같이 씁니다.
///
/// 이름 또는 순번 이름 옆에 순번/상한 알약을 붙이고, 오른쪽에 접기와 삭제를 둡니다. 띠는 놓인 폭을 끝까지 채웁니다.
private struct CollapsibleItemHeader: View {
    @Environment(\.manyakTheme) private var theme
    let title: String
    let count: String
    let isExpanded: Bool
    let onToggle: () -> Void
    /// 지울 수 없는 항목이면 `nil`입니다.
    let onDelete: (() -> Void)?
    var isDeleteEnabled = true

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: theme.spacing.compact) {
                Text(title)
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.textSubtle)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(count)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .padding(.horizontal, theme.spacing.compact)
                    .padding(.vertical, theme.spacing.inline)
                    .background(theme.colors.backgroundNeutralPressed, in: theme.shapes.pill)
                    .fixedSize()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: theme.spacing.inline) {
                CollapsibleHeaderButton(action: onToggle) {
                    ExpandToggleLabel(
                        expandTitle: CreateText.text("create_section_expand"),
                        collapseTitle: CreateText.text("create_section_collapse"),
                        isExpanded: isExpanded,
                        style: theme.typography.labelSmall,
                        iconSize: theme.sizes.iconTiny
                    )
                }
                if let onDelete {
                    CollapsibleHeaderButton(action: onDelete) {
                        Text(CreateText.text("create_supporting_delete"))
                            .manyakTextStyle(theme.typography.labelSmall)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .disabled(!isDeleteEnabled)
                    .accessibilityLabel(CreateText.format("create_supporting_delete_description", title))
                }
            }
        }
        .padding(.leading, theme.spacing.gutter)
        .padding(.trailing, theme.spacing.compact)
        .frame(minHeight: theme.sizes.control)
        .background(theme.colors.backgroundNeutral)
    }
}

/// 머리 줄의 작은 글자 버튼입니다.
private struct CollapsibleHeaderButton<Title: View>: View {
    @Environment(\.manyakTheme) private var theme
    let action: () -> Void
    @ViewBuilder let label: Title

    var body: some View {
        Button(action: action) {
            label
                .foregroundStyle(theme.colors.textSubtle)
                .padding(.horizontal, theme.spacing.compact)
                .frame(minHeight: theme.sizes.controlSmall)
                .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(theme.shapes.control))
        .frame(minHeight: theme.sizes.minimumTouchTarget)
    }
}
