import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 가입 뒤 다음 실행의 홈에서 여는 초대 코드 안내 시트입니다. 홈 탭 루트에 붙입니다.
///
/// 제출 중에는 입력, 등록과 닫기를 잠그고 끌어내리기로도 닫히지 않습니다. 등록하거나 닫으면 `onClose`를 부릅니다.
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
                    MyText.inviteOnboardingTitle(state.inviteReward.map { $0.formatted() } ?? MyText.amountPlaceholder)
                )
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
                Text(MyText.inviteOnboardingDescription)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            MyTextField(
                label: MyText.inviteCodeLabel,
                text: state.redeem.code,
                placeholder: MyText.inviteCodePlaceholder,
                message: state.redeem.failure.map { .error(MyText.inviteRedeemFailure($0)) },
                isEnabled: !state.isLocked,
                options: MyTextInput.Options(autocapitalization: .allCharacters, autocorrection: .no, returnKey: .done),
                limited: InviteCode.sanitized,
                onChange: { store.send(.codeChanged($0)) },
                onSubmit: { store.send(.submit) }
            )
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
        .manyakSheetContent(isLocked: state.isLocked, isDismissible: false)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .redeemed(let amount):
                    toast?.show(MyText.inviteRedeemed(amount.formatted()), length: .short)
                    onClose()
                case .dismissed:
                    onClose()
                }
            }
        }
    }
}
