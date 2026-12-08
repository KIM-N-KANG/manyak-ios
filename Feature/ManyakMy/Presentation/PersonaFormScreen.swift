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
                ManyakLoadFailedView(message: MyText.personaListLoadFailed, retryTitle: MyText.retry, onRetry: onRetry)
            case .notFound:
                ManyakContentUnavailableView(MyText.personaNotFound)
            case .ready:
                form
            }
        }
        .background(theme.colors.surface)
    }

    private var form: some View {
        ManyakFormScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                headline
                basicInfo
                ManyakFormTextField(
                    label: MyText.personaFeature,
                    text: state.feature,
                    placeholder: MyText.personaFeaturePlaceholder,
                    counter: MyText.counter(state.feature.utf16.count, PersonaFormStore.featureMaxLength),
                    message: state.errors.feature
                        ? .error(MyText.personaErrorFeature) : .hint(MyText.personaFeatureHint),
                    isEnabled: !state.isSubmitting,
                    options: ManyakFormTextField.Options(isSingleLine: false),
                    limited: PersonaFormStore.limitedFeature,
                    onChange: onFeature,
                    minimumLines: 5
                )
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.section)
            .padding(.bottom, theme.spacing.screenBottom)
        } bar: {
            ManyakButton(
                submitLabel,
                isInProgress: state.isSubmitting,
                fillsWidth: true,
                action: onSubmit
            )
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
            let row =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
                : AnyLayout(ManyakNameGenderRow(spacing: theme.spacing.compact))
            row {
                nameField
                genderField
            }
            .fixedSize(horizontal: false, vertical: true)
            Text(basicInfoMessage)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(basicInfoError ? theme.colors.textDanger : theme.colors.textSubtle)
        }
    }

    private var nameField: some View {
        ManyakFormTextField(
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
        // 고르지 않은 상태는 선택지로 두지 않아 한 번 고르면 다시 비울 수 없습니다.
        ManyakSelectField(
            MyText.personaGender,
            choices: PersonaGender.allCases.map { ManyakChoice(Optional($0), label: MyText.genderName($0)) },
            selection: state.gender,
            text: state.gender.map(MyText.genderName) ?? MyText.personaGender,
            isPlaceholder: state.gender == nil,
            hasError: state.errors.gender,
            isEnabled: !state.isSubmitting
        ) { $0.map(onGender) }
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
