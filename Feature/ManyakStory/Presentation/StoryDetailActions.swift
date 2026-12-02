import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 상세 하단의 좋아요 버튼입니다. 누른 상태는 채운 하트와 textDanger입니다. 옆 채팅 시작 버튼과 짝인 시스템
/// `.bordered` 원입니다.
struct StoryLikeButton: View {
    @Environment(\.manyakTheme) private var theme

    let isLiked: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(isLiked ? ManyakIcon.heartFilled : .heartOutline)
                .resizable()
                .manyakIconFrame(theme.sizes.tabIcon, scaledLike: theme.typography.labelLarge)
                .foregroundStyle(isLiked ? theme.colors.textDanger : theme.colors.text)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .tint(theme.colors.text)
        .accessibilityLabel(isLiked ? StoryDetailText.unlike : StoryDetailText.like)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isLiked)
        // 요청 중에도 누른 상태의 색을 둡니다. 비활성 색으로 바꾸면 낙관 반영 뒤 하트가 깜빡입니다. 중복 누르기는 Store가 버립니다.
        .allowsHitTesting(isEnabled)
    }
}

/// 상세 옵션 시트입니다. 소유자에게만 수정하기와 삭제하기를 두고 신고하기는 늘 둡니다.
struct StoryDetailOptionsSheet: View {
    let detail: StoryDetail
    let onChoose: (StoryDetailOption) -> Void

    var body: some View {
        ManyakOptionsSheet(
            kind: detail.isOwner ? StoryDetailText.kindMine : StoryDetailText.kindStory,
            title: detail.title
        ) {
            if detail.isOwner {
                ManyakOptionRow(StoryDetailText.edit, icon: .edit) { onChoose(.edit) }
            }
            ManyakOptionRow(StoryReportLabels.action, icon: .alertTriangle) { onChoose(.report) }
            if detail.isOwner {
                ManyakOptionRow(StoryDetailText.delete, icon: .delete, isDestructive: true) { onChoose(.delete) }
            }
        }
    }
}
