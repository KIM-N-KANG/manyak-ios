import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 가입 뒤 다음 실행의 홈에서 여는 초대 코드 안내 시트입니다. 셸이 홈 탭 루트에서 대기 표시가 있는 동안 띄웁니다.
///
/// 끌어내리기로는 닫히지 않고 닫기나 등록으로만 닫힙니다. 제출 중에는 입력, 등록과 닫기를 잠급니다.
/// 등록하거나 닫으면 대기 표시를 지우고 `onClose`를 부릅니다. 대기 표시로 띄우는 쪽은 `onClose`에서 할 일이 없습니다.
/// 초기 초점은 시트 자체라 키보드를 바로 올리지 않습니다.
public struct InviteOnboardingSheet: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: InviteOnboardingStore
    private let onClose: () -> Void

    public init(store: InviteOnboardingStore, onClose: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onClose = onClose
    }

    public var body: some View {
        let state = store.state
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(
                    MyText.inviteOnboardingTitle(state.inviteReward.map(CreditText.amount) ?? MyText.amountPlaceholder)
                )
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
                Text(MyText.inviteOnboardingDescription)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            ManyakFormTextField(
                label: MyText.inviteCodeLabel,
                text: state.redeem.code,
                placeholder: MyText.inviteCodePlaceholder,
                message: state.redeem.failure.map { .error(MyText.inviteRedeemFailure($0)) },
                isEnabled: !state.isLocked,
                options: ManyakFormTextField.Options(autocapitalization: .characters, disablesAutocorrection: true),
                limited: InviteCode.sanitized,
                onChange: { store.send(.codeChanged($0)) },
                onSubmit: { store.send(.submit) }
            )
        }
        .manyakSheetContent(isLocked: state.isLocked, isDismissible: false, actionsSpacing: theme.spacing.block) {
            VStack(spacing: theme.spacing.compact) {
                ManyakButton(
                    state.redeem.isSubmitting ? MyText.inviteOnboardingSubmitting : MyText.inviteOnboardingSubmit,
                    isInProgress: state.redeem.isSubmitting,
                    fillsWidth: true
                ) {
                    store.send(.submit)
                }
                ManyakButton(MyText.inviteOnboardingSkip, role: .neutral, fillsWidth: true) {
                    store.send(.skip)
                }
                .disabled(state.isLocked)
            }
        }
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .redeemed(let amount):
                    // 제출자가 이번 달 상한이면 서버가 0을 주므로 Android처럼 정책 보상액으로 알립니다.
                    toast?.show(
                        MyText.inviteRedeemed(CreditText.amount(store.state.inviteReward ?? amount)),
                        length: .short
                    )
                    onClose()
                case .dismissed:
                    onClose()
                }
            }
        }
    }
}
