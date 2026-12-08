import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 친구 초대 화면의 본문입니다. 상태만으로 그립니다.
/// 보상 안내, 내 코드와 이번 달 보상 횟수, 복사와 공유, 받은 코드 등록, 이용 안내 순서입니다.
struct InviteContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: InviteState
    let onRetry: () -> Void
    /// 공유 버튼이 시스템 공유 시트에 넘길 문구입니다. 코드가 없으면 `nil`이고 버튼을 끕니다.
    let shareContent: InviteShareContent?
    let onCopy: () -> Void
    let onShare: () -> Void
    let onCodeChange: (String) -> Void
    let onSubmit: () -> Void

    var body: some View {
        ManyakFormScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                headline
                myCode.manyakOnNeutralBox()
                redeem
                guide
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.section)
            .padding(.bottom, theme.spacing.screenBottom)
        }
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
            // 불러온 카드와 같은 배치에 자리 표시 값을 넣어 카드 높이가 같습니다. 서버는 이번 달 보상 줄을 늘 줍니다.
            ManyakSkeleton {
                VStack(spacing: theme.spacing.component) {
                    codeLines(code: "AB3XK9QZ", monthlyReward: (0, 10))
                        .manyakSkeletonPlaceholder()
                    HStack(spacing: theme.spacing.compact) {
                        ForEach([MyText.inviteCopyCode, MyText.inviteShare], id: \.self) { title in
                            ManyakButton(title, fillsWidth: true, fillsHeight: true) {}
                                .manyakSkeletonShape(theme.shapes.pill)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(theme.spacing.gutter)
            .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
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
            .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
        default:
            VStack(spacing: theme.spacing.component) {
                codeLines(code: state.code ?? "", monthlyReward: state.monthlyReward)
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
                    if let shareContent {
                        InviteShareButton(content: shareContent, onTap: onShare)
                    } else {
                        ManyakButton(MyText.inviteShare, fillsWidth: true, fillsHeight: true) {}
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .disabled(state.code == nil)
            }
            .padding(theme.spacing.gutter)
            .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
        }
    }

    /// 내 코드 이름표, 코드와 이번 달 보상 횟수입니다.
    private func codeLines(code: String, monthlyReward: (count: Int, limit: Int)?) -> some View {
        VStack(spacing: theme.spacing.inline) {
            Text(MyText.inviteMyCode)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.textSubtle)
            Text(code)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .textSelection(.enabled)
            if let reward = monthlyReward {
                Text(MyText.inviteMonthlyReward(reward.count, reward.limit))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var redeem: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(MyText.inviteRedeemTitle)
                .manyakTextStyle(theme.typography.titleMedium)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            ManyakFormTextField(
                label: MyText.inviteCodeLabel,
                text: state.redeem.code,
                placeholder: MyText.inviteCodePlaceholder,
                message: state.redeem.failure.map { .error(MyText.inviteRedeemFailure($0)) },
                isEnabled: !state.redeem.isSubmitting,
                options: ManyakFormTextField.Options(autocapitalization: .characters, disablesAutocorrection: true),
                limited: InviteCode.sanitized,
                onChange: onCodeChange,
                onSubmit: onSubmit,
                accessory: AnyView(
                    ManyakButton(
                        state.redeem.isSubmitting ? MyText.inviteRedeemSubmitting : MyText.inviteRedeemSubmit,
                        role: .neutral,
                        isInProgress: state.redeem.isSubmitting,
                        fillsHeight: true,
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

/// 시스템 공유 버튼입니다. 모양은 옆의 채움 버튼과 같은 시스템 스타일이고 제목은 메일 같은 앱의 제목 칸에 들어갑니다.
///
/// 시스템 공유 버튼은 누름을 알려 주지 않아 버튼 스타일에서 실행을 받아 분석을 기록합니다.
/// 손가락 탭뿐 아니라 VoiceOver, 스위치 제어와 키보드로 누를 때도 같은 경로를 지납니다.
private struct InviteShareButton: View {
    @Environment(\.manyakTheme) private var theme

    let content: InviteShareContent
    let onTap: () -> Void

    var body: some View {
        ShareLink(item: content.message, subject: Text(content.subject)) {
            Text(MyText.inviteShare)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.textInverse)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(TrackingProminentStyle(onTrigger: onTap))
        .tint(theme.colors.brand)
        .controlSize(.large)
    }
}

private struct TrackingProminentStyle: PrimitiveButtonStyle {
    let onTrigger: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            onTrigger()
            configuration.trigger()
        } label: {
            configuration.label
        }
        .buttonStyle(.borderedProminent)
    }
}
