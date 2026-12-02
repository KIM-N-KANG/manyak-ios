import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 상세 하단의 좋아요 버튼입니다. 누른 상태는 채운 하트와 textDanger, 아닌 상태는 빈 하트와 text입니다.
///
/// 옆 채팅 시작 버튼과 같은 높이의 시스템 채움 원입니다. 바탕은 불투명한 중립 회색(backgroundNeutralRaised)이라
/// 막대 뒤로 어두운 그림이 지나가도 원과 하트가 비치지 않고 그대로 보입니다.
struct StoryLikeButton: View {
    @Environment(\.manyakTheme) private var theme

    let isLiked: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(isLiked ? ManyakIcon.heartFilled : .heartOutline)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(theme.sizes.toolbarIcon, scaledLike: theme.typography.labelLarge)
                .foregroundStyle(isLiked ? theme.colors.textDanger : theme.colors.text)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .controlSize(.extraLarge)
        .tint(theme.colors.backgroundNeutralRaised)
        .accessibilityLabel(isLiked ? StoryDetailText.unlike : StoryDetailText.like)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isLiked)
        // 요청 중에도 누른 상태의 색을 둡니다. 비활성 색으로 바꾸면 낙관 반영 뒤 하트가 깜빡입니다. 중복 누르기는 Store가 버립니다.
        .allowsHitTesting(isEnabled)
    }
}

/// 상세 더보기 옵션입니다. 소유자에게만 수정하기와 삭제하기를 두고 신고하기는 늘 둡니다. 삭제는 맨 아래입니다.
enum StoryDetailOptions {
    static func options(isOwner: Bool) -> [ManyakOption<StoryDetailOption>] {
        var options: [ManyakOption<StoryDetailOption>] = []
        if isOwner {
            options.append(ManyakOption(.edit, label: StoryDetailText.edit, icon: .edit))
        }
        options.append(ManyakOption(.report, label: StoryReportLabels.action, icon: .alertTriangle))
        if isOwner {
            options.append(ManyakOption(.delete, label: StoryDetailText.delete, icon: .delete, isDestructive: true))
        }
        return options
    }
}
