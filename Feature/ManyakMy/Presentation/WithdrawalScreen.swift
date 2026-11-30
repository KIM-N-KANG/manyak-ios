import ManyakDesignSystem
import SwiftUI

/// 앱 안 회원 탈퇴 화면입니다. 네 항목을 모두 확인해야 하단 위험색 버튼이 켜집니다.
///
/// 서버가 탈퇴를 확인하면 Store가 세션 종료를 시작하고, 루트가 시작 화면으로 바뀔 때까지 잠근 채 둡니다.
public struct WithdrawalScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: WithdrawalStore

    public init(store: WithdrawalStore) {
        _store = State(wrappedValue: store)
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.block) {
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        Text(MyText.withdrawalTitle)
                            .manyakTextStyle(theme.typography.titleLarge)
                            .foregroundStyle(theme.colors.text)
                            .accessibilityAddTraits(.isHeader)
                        Text(MyText.withdrawalDescription)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                    VStack(alignment: .leading, spacing: theme.spacing.component) {
                        ForEach(WithdrawalConfirmation.allCases, id: \.self) { item in
                            WithdrawalCheckRow(
                                item: item,
                                isChecked: state.checked.contains(item),
                                onToggle: { store.send(.toggle(item)) }
                            )
                            .disabled(state.isSubmitting)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.section)
                .padding(.bottom, theme.spacing.screenBottom)
            }
            ManyakButton(
                state.isSubmitting ? MyText.withdrawalSubmitting : MyText.withdrawalSubmit,
                role: .destructive,
                isInProgress: state.isSubmitting,
                fillsWidth: true
            ) {
                store.send(.submit)
            }
            .disabled(!state.canSubmit)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
        }
        .background(theme.colors.surface)
        .navigationTitle(MyText.withdrawal)
        .navigationBarTitleDisplayMode(.inline)
        // 요청이 끝나기 전에 나가면 Store와 함께 요청이 취소돼 탈퇴 여부를 알 수 없어 뒤로 동작을 모두 막습니다.
        .navigationBarBackButtonHidden(state.isSubmitting)
        .manyakBlocksInteractivePop(state.isSubmitting)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .failed: toast?.show(MyText.withdrawalFailed, length: .short)
                }
            }
        }
    }
}

/// 체크박스와 확인 문장, 그 아래 설명입니다. 행 전체가 토글입니다.
private struct WithdrawalCheckRow: View {
    @Environment(\.manyakTheme) private var theme

    let item: WithdrawalConfirmation
    let isChecked: Bool
    let onToggle: () -> Void

    var body: some View {
        let text = MyText.withdrawalConfirmation(item)
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: theme.spacing.component) {
                ZStack {
                    if isChecked {
                        theme.shapes.checkbox.fill(theme.colors.brand)
                        Image(ManyakIcon.check)
                            .resizable()
                            .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMediumStrong)
                            .foregroundStyle(theme.colors.textInverse)
                    } else {
                        theme.shapes.checkbox.fill(theme.colors.surface)
                        theme.shapes.checkbox.strokeBorder(
                            theme.colors.border,
                            lineWidth: theme.sizes.selectionBorderWidth
                        )
                    }
                }
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyMediumStrong)
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(text.title)
                        .manyakTextStyle(theme.typography.bodyMediumStrong)
                        .foregroundStyle(theme.colors.text)
                    Text(text.detail)
                        .manyakTextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.textSubtle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(theme.spacing.component)
            .background(theme.colors.surfaceRaised, in: theme.shapes.card)
            .contentShape(theme.shapes.card)
        }
        .buttonStyle(.manyakPressable(theme.shapes.card))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChecked ? [.isButton, .isSelected] : .isButton)
    }
}
