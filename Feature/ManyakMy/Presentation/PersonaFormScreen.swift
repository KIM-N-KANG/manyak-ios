import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 페르소나 생성과 수정 화면입니다. 이름과 성별을 한 줄에 두고 그 아래 특징을 두며 하단에 저장 버튼을 고정합니다.
///
/// 저장하면 `onClose`로 들어온 화면(관리 목록이나 스토리 상세)에 돌아갑니다.
public struct PersonaFormScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: PersonaFormStore
    private let onClose: () -> Void

    public init(store: PersonaFormStore, onClose: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onClose = onClose
    }

    public var body: some View {
        let isEditing = store.state.isEditing
        PersonaFormContent(
            state: store.state,
            onRetry: { store.send(.retry) },
            onName: { store.send(.nameChanged($0)) },
            onGender: { store.send(.genderSelected($0)) },
            onFeature: { store.send(.featureChanged($0)) },
            onSubmit: { store.send(.submit) }
        )
        .navigationTitle(isEditing ? MyText.personaEditHeader : MyText.personaCreateHeader)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .saved:
                    toast?.show(isEditing ? MyText.personaUpdated : MyText.personaCreated, length: .short)
                    onClose()
                case .saveFailed:
                    toast?.show(isEditing ? MyText.personaUpdateFailed : MyText.personaCreateFailed, length: .short)
                case .limitReached:
                    toast?.show(MyText.personaLimitReached, length: .short)
                }
            }
        }
    }
}

struct PersonaFormContent: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakTheme) private var theme

    let state: PersonaFormState
    let onRetry: () -> Void
    let onName: (String) -> Void
    let onGender: (PersonaGender) -> Void
    let onFeature: (String) -> Void
    let onSubmit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch state.load {
            case .loading:
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: theme.spacing.component) {
                    Text(MyText.personaListLoadFailed)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .multilineTextAlignment(.center)
                    ManyakButton(MyText.retry, role: .neutral, action: onRetry)
                }
                .padding(.horizontal, theme.spacing.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .notFound:
                Text(MyText.personaNotFound)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                form
            }
        }
        .background(theme.colors.surface)
    }

    private var form: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.block) {
                    headline
                    basicInfo
                    MyTextField(
                        label: MyText.personaFeature,
                        text: state.feature,
                        placeholder: MyText.personaFeaturePlaceholder,
                        counter: MyText.counter(state.feature.utf16.count, PersonaFormStore.featureMaxLength),
                        message: state.errors.feature
                            ? .error(MyText.personaErrorFeature) : .hint(MyText.personaFeatureHint),
                        isEnabled: !state.isSubmitting,
                        options: MyTextInput.Options(isSingleLine: false, returnKey: .default),
                        limited: PersonaFormStore.limitedFeature,
                        onChange: onFeature,
                        minimumLines: 5
                    )
                }
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.section)
                .padding(.bottom, theme.spacing.screenBottom)
            }
            .scrollDismissesKeyboard(.interactively)
            ManyakButton(
                submitLabel,
                isInProgress: state.isSubmitting,
                fillsWidth: true,
                action: onSubmit
            )
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
        }
    }

    private var submitLabel: String {
        switch (state.isEditing, state.isSubmitting) {
        case (false, false): MyText.personaCreateSubmit
        case (false, true): MyText.personaCreateSubmitting
        case (true, false): MyText.personaEditSubmit
        case (true, true): MyText.personaEditSubmitting
        }
    }

    @ViewBuilder private var headline: some View {
        if state.isEditing {
            Text(MyText.personaEditDescription)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
        } else {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(MyText.personaCreateTitle)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                Text(MyText.personaCreateDescription)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
    }

    /// 이름과 성별을 한 줄에 두고 그 아래 안내 또는 오류를 둡니다. 오류는 이름을 먼저 보입니다.
    private var basicInfo: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(MyText.personaBasicInfo)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            // 접근성 글자 크기에서는 이름 칸이 좁아지지 않게 성별을 아래 줄로 내립니다.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    nameField
                    genderField
                }
            } else {
                HStack(alignment: .top, spacing: theme.spacing.compact) {
                    nameField
                    genderField
                        .fixedSize()
                }
            }
            Text(basicInfoMessage)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(basicInfoError ? theme.colors.textDanger : theme.colors.textSubtle)
        }
    }

    private var nameField: some View {
        MyTextField(
            label: MyText.personaName,
            text: state.name,
            placeholder: MyText.personaNamePlaceholder,
            counter: MyText.counter(state.name.utf16.count, PersonaFormStore.nameMaxLength),
            message: nil,
            isEnabled: !state.isSubmitting,
            limited: PersonaFormStore.limitedName,
            onChange: onName,
            hidesLabel: true,
            hasError: state.errors.name
        )
    }

    private var genderField: some View {
        PersonaGenderSelect(
            gender: state.gender,
            hasError: state.errors.gender,
            isEnabled: !state.isSubmitting,
            onSelect: onGender
        )
    }

    private var basicInfoError: Bool {
        state.errors.name || state.errors.gender
    }

    private var basicInfoMessage: String {
        if state.errors.name { return MyText.personaErrorName }
        if state.errors.gender { return MyText.personaErrorGender }
        return MyText.personaBasicInfoHint
    }
}

/// 성별 고르기입니다. 시스템 메뉴로 "남성", "여성"을 엽니다. 고르지 않았으면 "성별"을 자리 표시로 둡니다.
private struct PersonaGenderSelect: View {
    @Environment(\.manyakTheme) private var theme

    let gender: PersonaGender?
    let hasError: Bool
    let isEnabled: Bool
    let onSelect: (PersonaGender) -> Void

    var body: some View {
        Menu {
            ForEach(PersonaGender.allCases, id: \.self) { option in
                Button(MyText.genderName(option)) { onSelect(option) }
            }
        } label: {
            HStack(spacing: theme.spacing.inline) {
                Text(gender.map(MyText.genderName) ?? MyText.personaGender)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(gender == nil ? theme.colors.textSubtlest : theme.colors.text)
                Image(ManyakIcon.chevronDown)
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.surfaceRaised, in: theme.shapes.control)
            .overlay {
                theme.shapes.control.strokeBorder(
                    hasError ? theme.colors.borderDanger : theme.colors.border,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
        }
        .manyakMinimumTouchTarget()
        .disabled(!isEnabled)
        .accessibilityLabel(MyText.personaGender)
        .accessibilityValue(gender.map(MyText.genderName) ?? "")
    }
}
