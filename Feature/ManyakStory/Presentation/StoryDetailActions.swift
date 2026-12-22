import ManyakDesignSystem
import ManyakReport
import SwiftUI

/// 상세 하단의 좋아요 버튼입니다. 누른 상태는 채운 하트와 textDanger, 아닌 상태는 빈 하트와 text입니다.
///
/// 옆 채팅 시작 버튼과 같은 높이의 시스템 유리 원입니다.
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
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.extraLarge)
        .accessibilityLabel(isLiked ? StoryDetailText.unlike : StoryDetailText.like)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isLiked)
        // 요청 중에도 누른 상태의 색을 둡니다. 비활성 색으로 바꾸면 낙관 반영 뒤 하트가 깜빡입니다. 중복 누르기는 Store가 버립니다.
        .allowsHitTesting(isEnabled)
    }
}

/// 상세 더보기 옵션입니다. 소유자에게는 수정하기와 삭제하기를, 아니면 신고하기와 작성자 차단하기를 "관리" 묶음에 둡니다.
/// 삭제는 맨 아래이고, 작성자가 없는 스토리에는 차단을 두지 않습니다.
enum StoryDetailOptions {
    static func options(for detail: StoryDetail?) -> [ManyakOption<StoryDetailOption>] {
        guard detail?.isOwner == true else {
            var options: [ManyakOption<StoryDetailOption>] = [
                ManyakOption(.report, label: StoryReportLabels.action, icon: .alertTriangle, group: .manage)
            ]
            if detail?.canBlockAuthor == true {
                options.append(
                    ManyakOption(.blockAuthor, label: StoryDetailText.blockAuthor, icon: .userX, group: .manage)
                )
            }
            return options
        }
        return [
            ManyakOption(.edit, label: StoryDetailText.edit, icon: .edit, group: .manage),
            ManyakOption(.delete, label: StoryDetailText.delete, icon: .delete, group: .manage, isDestructive: true),
        ]
    }
}
