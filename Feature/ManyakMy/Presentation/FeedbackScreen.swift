import ManyakDesignSystem
import SwiftUI

/// 피드백 작성 화면입니다. 마이 탭 스택의 하단 탭 없는 화면이고 하단에 보내기 버튼을 고정합니다.
public struct FeedbackScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: FeedbackStore

    public init(store: FeedbackStore) {
        _store = State(wrappedValue: store)
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.block) {
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        Text(MyText.feedbackTitle)
                            .manyakTextStyle(theme.typography.titleLarge)
                            .foregroundStyle(theme.colors.text)
                            .accessibilityAddTraits(.isHeader)
                        Text(MyText.feedbackDescription)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                    MyTextField(
                        label: MyText.feedbackBodyLabel,
                        text: state.body,
                        placeholder: MyText.feedbackBodyPlaceholder,
                        counter: MyText.counter(state.body.utf16.count, FeedbackRule.bodyMaxLength),
                        isEnabled: !state.isSubmitting,
                        options: MyTextInput.Options(isSingleLine: false, returnKey: .default),
                        limited: FeedbackStore.limitedBody,
                        onChange: { store.send(.bodyChanged($0)) },
                        hasError: state.errors.body,
                        minimumLines: 5
                    )
                    MyTextField(
                        label: MyText.feedbackEmailLabel,
                        text: state.email,
                        placeholder: MyText.feedbackEmailPlaceholder,
                        message: state.errors.email
                            ? .error(MyText.feedbackErrorEmail) : .hint(MyText.feedbackEmailDescription),
                        isEnabled: !state.isSubmitting,
                        options: MyTextInput.Options(
                            keyboardType: .emailAddress,
                            autocapitalization: .none,
                            autocorrection: .no,
                            textContentType: .emailAddress
                        ),
                        limited: FeedbackStore.limitedEmail,
                        onChange: { store.send(.emailChanged($0)) }
                    )
                }
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.section)
                .padding(.bottom, theme.spacing.screenBottom)
            }
            .scrollDismissesKeyboard(.interactively)
            // 빈 본문 오류는 보내기 버튼 바로 위에 둡니다. 본문 칸은 테두리만 위험색으로 바꿉니다.
            if state.errors.body {
                Text(MyText.feedbackErrorEmpty)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textDanger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.top, theme.spacing.compact)
            }
            ManyakButton(
                state.isSubmitting ? MyText.feedbackSubmitting : MyText.feedbackSubmit,
                isInProgress: state.isSubmitting,
                fillsWidth: true
            ) {
                store.send(.submit)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
        }
        .background(theme.colors.surface)
        .navigationTitle(MyText.feedback)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .submitted: toast?.show(MyText.feedbackSubmitted, length: .short)
                case .failed: toast?.show(MyText.feedbackSubmitFailed, length: .short)
                }
            }
        }
    }
}
