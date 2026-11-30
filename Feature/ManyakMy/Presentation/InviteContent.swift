import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 친구 초대 화면의 본문입니다. 상태만으로 그립니다.
/// 보상 안내, 내 코드와 이번 달 보상 횟수, 복사와 공유, 받은 코드 등록, 이용 안내 순서입니다.
struct InviteContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: InviteState
    let onRetry: () -> Void
    let onCopy: () -> Void
    let onShare: () -> Void
    let onCodeChange: (String) -> Void
    let onSubmit: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                headline
                myCode
                redeem
                guide
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.section)
            .padding(.bottom, theme.spacing.screenBottom)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(theme.colors.surface)
    }

    private var rewardText: String {
        state.inviteReward.map(CreditText.amount) ?? MyText.amountPlaceholder
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(MyText.inviteTitle)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            Text(MyText.inviteDescription(rewardText))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
        }
    }

    @ViewBuilder private var myCode: some View {
        switch state.load {
        case .loading where state.invite == nil:
            ManyakSkeleton {
                ManyakSkeletonBlock(shape: theme.shapes.card)
                    .frame(height: theme.sizes.control * 3)
            }
        case .failed where state.invite == nil:
            VStack(spacing: theme.spacing.component) {
                Text(MyText.inviteCodeLoadFailed)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .multilineTextAlignment(.center)
                ManyakButton(MyText.retry, role: .neutral, action: onRetry)
            }
            .frame(maxWidth: .infinity)
            .padding(theme.spacing.gutter)
            .background(theme.colors.surfaceRaised, in: theme.shapes.card)
        default:
            VStack(spacing: theme.spacing.component) {
                VStack(spacing: theme.spacing.inline) {
                    Text(MyText.inviteMyCode)
                        .manyakTextStyle(theme.typography.labelLarge)
                        .foregroundStyle(theme.colors.textSubtle)
                    Text(state.code ?? "")
                        .manyakTextStyle(theme.typography.titleLarge)
                        .foregroundStyle(theme.colors.text)
                        .textSelection(.enabled)
                    if let reward = state.monthlyReward {
                        Text(MyText.inviteMonthlyReward(reward.count, reward.limit))
                            .manyakTextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                // 한쪽 문구가 큰 글자에서 두 줄이 되어도 두 버튼 높이를 맞춥니다.
                HStack(spacing: theme.spacing.compact) {
                    ManyakButton(
                        MyText.inviteCopyCode,
                        role: .neutral,
                        fillsWidth: true,
                        fillsHeight: true,
                        action: onCopy
                    )
                    ManyakButton(MyText.inviteShare, fillsWidth: true, fillsHeight: true, action: onShare)
                }
                .fixedSize(horizontal: false, vertical: true)
                .disabled(state.code == nil)
            }
            .padding(theme.spacing.gutter)
            .background(theme.colors.surfaceRaised, in: theme.shapes.card)
        }
    }

    private var redeem: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(MyText.inviteRedeemTitle)
                .manyakTextStyle(theme.typography.titleMedium)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            MyTextField(
                label: MyText.inviteCodeLabel,
                text: state.redeem.code,
                placeholder: MyText.inviteCodePlaceholder,
                message: state.redeem.failure.map { .error(MyText.inviteRedeemFailure($0)) },
                isEnabled: !state.redeem.isSubmitting,
                options: MyTextInput.Options(
                    autocapitalization: .allCharacters,
                    autocorrection: .no,
                    returnKey: .done
                ),
                limited: InviteCode.sanitized,
                onChange: onCodeChange,
                onSubmit: onSubmit,
                accessory: AnyView(
                    ManyakButton(
                        state.redeem.isSubmitting ? MyText.inviteRedeemSubmitting : MyText.inviteRedeemSubmit,
                        role: .neutral,
                        isInProgress: state.redeem.isSubmitting,
                        fillsHeight: true,
                        shape: .control,
                        controlSize: .regular,
                        action: onSubmit
                    )
                )
            )
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(MyText.inviteGuideTitle)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .accessibilityAddTraits(.isHeader)
            ForEach(MyText.inviteGuideLines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: theme.spacing.compact) {
                    Text(verbatim: "•")
                        .accessibilityHidden(true)
                    Text(line)
                }
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
            }
        }
    }
}
