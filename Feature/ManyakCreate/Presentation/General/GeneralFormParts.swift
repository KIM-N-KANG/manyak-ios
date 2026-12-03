import ManyakDesignSystem
import PhotosUI
import SwiftUI

/// 탭 내용이 함께 읽는 상태, 보내기와 초점입니다.
struct GeneralFormContext {
    let state: GeneralCreateState
    let send: (GeneralCreateIntent) -> Void
    let focus: FocusState<AnyHashable?>.Binding

    var isEnabled: Bool { state.isEditable }

    func message(_ target: GeneralFieldTarget) -> String? {
        state.error(target).map { GeneralText.error($0, field: target.field) }
    }
}

/// 이름표, 입력창, 안내 또는 오류를 묶은 칸 하나입니다. 오류가 있으면 안내 자리를 오류가 대신합니다.
struct GeneralTextInput: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext
    let target: GeneralFieldTarget
    var label: String?
    var isRequired = true
    var placeholder: String?
    var hint: String?
    var minimumLines = 1
    /// 묶음이 이름표와 오류를 대신 보이면 끕니다. 그때 오류는 테두리로만 보입니다.
    var showsFrame = true

    var body: some View {
        let name = label ?? GeneralText.name(target.field)
        let error = context.message(target)
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            if showsFrame {
                KeywordSectionLabel(text: name, isRequired: isRequired)
            }
            ManyakFormTextField(
                label: name,
                text: context.state.form.text(at: target),
                placeholder: placeholder,
                counter: counter,
                message: showsFrame ? (error.map { .error($0) } ?? hint.map { .hint($0) }) : nil,
                isEnabled: context.isEnabled,
                options: ManyakFormTextField.Options(
                    isSingleLine: target.field.isSingleLine,
                    keyboardType: target.field == .minTurns ? .numberPad : .default
                ),
                limited: target.field.accept,
                onChange: { context.send(.edit(target, $0)) },
                hidesLabel: true,
                hasError: !showsFrame && error != nil,
                minimumLines: minimumLines,
                focus: ManyakFormTextField.Focus(context.focus, id: target)
            )
        }
        .id(target)
    }

    /// 글자 수와 상한입니다. 최소 턴 수는 글자 수 대신 단위를 둡니다.
    private var counter: String? {
        if target.field == .minTurns { return CreateText.text("general_min_turns_unit") }
        guard let limit = target.field.limit else { return nil }
        return CreateText.format("general_item_count", context.state.form.text(at: target).count, limit)
    }
}

/// 칸 아래 안내입니다. 오류가 있으면 같은 자리에 위험색 오류를 둡니다.
struct GeneralFieldHint: View {
    @Environment(\.manyakTheme) private var theme
    let error: String?
    var hint: String?

    var body: some View {
        if let text = error ?? hint {
            Text(text)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(error == nil ? theme.colors.textSubtle : theme.colors.textDanger)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 이름과 성별 한 줄입니다. 이름 오류를 성별 오류보다 먼저 한 자리에 보입니다.
struct GeneralBasicInfo: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let context: GeneralFormContext
    let character: GeneralCharacter
    /// 주변 인물이면 그 ID입니다. 주인공은 `nil`입니다.
    let itemId: String?
    let placeholder: String
    let hint: String

    var body: some View {
        let nameTarget =
            itemId.map { GeneralFieldTarget.character(.characterName, $0) } ?? GeneralFieldTarget(.protagonistName)
        let genderTarget =
            itemId.map { GeneralFieldTarget.character(.characterGender, $0) } ?? GeneralFieldTarget(.protagonistGender)
        let genderError = context.state.error(genderTarget) != nil
        // 접근성 글자 크기에서는 이름 칸이 좁아지지 않게 성별을 아래 줄에 둡니다.
        let row =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(alignment: .top, spacing: theme.spacing.compact))
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("general_basic_info"), isRequired: true)
            row {
                GeneralTextInput(context: context, target: nameTarget, placeholder: placeholder, showsFrame: false)
                    .layoutPriority(3)
                CreateGenderSelect(
                    choices: CharacterGender.allCases.map { ManyakChoice(Optional($0), label: GeneralText.gender($0)) },
                    selection: character.gender,
                    text: character.gender.map(GeneralText.gender) ?? CreateText.text("general_gender"),
                    isPlaceholder: character.gender == nil,
                    hasError: genderError,
                    isEnabled: context.isEnabled
                ) { gender in
                    if let gender { context.send(.setGender(genderTarget, gender)) }
                }
                .layoutPriority(2)
                .id(genderTarget)
            }
            .fixedSize(horizontal: false, vertical: true)
            GeneralFieldHint(error: context.message(nameTarget) ?? context.message(genderTarget), hint: hint)
        }
    }
}

/// 표지와 주변 인물 이미지 칸입니다. 왼쪽 미리보기와 오른쪽 추가, 변경, 삭제를 둡니다.
///
/// 사진 선택기는 호환 형식으로 받아 HEIC 사진도 JPEG로 받습니다. 사진 보관함 권한을 묻지 않습니다.
struct GeneralImageField: View {
    @Environment(\.manyakTheme) private var theme
    @State private var item: PhotosPickerItem?
    let context: GeneralFormContext
    let slot: GeneralImageSlot
    let label: String
    let ratioHint: String
    var description: String?

    var body: some View {
        let image = context.state.form.image(at: slot)
        let isBusy = context.state.uploading.contains(slot)
        let reviewError = context.message(slot.reviewTarget)
        let isInvalid = context.state.invalidImages.contains(slot) || reviewError != nil
        let isEnabled = context.isEnabled && !isBusy
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: label)
            HStack(alignment: .center, spacing: theme.spacing.gutter) {
                preview(image, isBusy: isBusy, isInvalid: isInvalid)
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    HStack(spacing: theme.spacing.compact) {
                        PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .compatible) {
                            GeneralImageButtonLabel(
                                text: CreateText.text(key: image == nil ? "general_image_add" : "general_image_change"),
                                isEnabled: isEnabled
                            )
                        }
                        if image != nil {
                            Button {
                                context.send(.removeImage(slot))
                            } label: {
                                GeneralImageButtonLabel(
                                    text: CreateText.text("general_image_remove"),
                                    isEnabled: isEnabled
                                )
                            }
                            .accessibilityLabel(CreateText.format("general_remove_named", label))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(theme.colors.text)
                    .disabled(!isEnabled)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(ratioHint)
                        Text(CreateText.text("general_image_hint"))
                    }
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                }
            }
            if context.state.invalidImages.contains(slot) {
                GeneralFieldHint(error: CreateText.text("general_image_invalid"))
            } else if let reviewError {
                GeneralFieldHint(error: reviewError)
            }
            if let description {
                GeneralFieldHint(error: nil, hint: description)
            }
        }
        .id(slot.reviewTarget)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            item = nil
            context.send(.pickImage(slot) { try? await picked.loadTransferable(type: Data.self) })
        }
    }

    /// 누르면 버튼과 같이 사진을 고르지만 같은 동작이 둘이라 VoiceOver에서는 뺍니다.
    private func preview(_ image: GeneralStoryImage?, isBusy: Bool, isInvalid: Bool) -> some View {
        let ratio = slot.kind.ratio
        return Color.clear
            .frame(width: theme.sizes.studioCoverWidth, height: theme.sizes.studioCoverWidth / ratio)
            .background(theme.colors.backgroundNeutral)
            .overlay {
                if let url = image?.displayURL {
                    ManyakRemoteImage(url: url)
                } else {
                    Image(ManyakIcon.manyakSymbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: theme.sizes.mascotAvatar)
                        .foregroundStyle(theme.colors.textSubtlest)
                }
            }
            .overlay {
                if isBusy {
                    ZStack {
                        theme.colors.backgroundOnImageDark
                        ManyakProgressView(tint: \.textOnImage)
                    }
                }
            }
            .clipShape(theme.shapes.thumbnail)
            .overlay {
                theme.shapes.thumbnail.strokeBorder(
                    isInvalid ? theme.colors.borderDanger : theme.colors.border,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
            .accessibilityHidden(true)
    }
}

private struct GeneralImageButtonLabel: View {
    @Environment(\.manyakTheme) private var theme
    let text: String
    let isEnabled: Bool

    var body: some View {
        Text(text)
            .manyakTextStyle(theme.typography.labelSmall)
            .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
            .manyakMinimumTouchTarget()
    }
}

/// 분량 배분 슬라이더입니다. 숫자가 바뀌어도 양쪽 글자 폭이 흔들리지 않게 가장 넓은 값의 자리를 잡아 둡니다.
struct GeneralRatioField: View {
    @Environment(\.manyakTheme) private var theme
    let context: GeneralFormContext

    var body: some View {
        let ratio = context.state.form.descriptionRatio
        let range = GeneralStoryForm.ratioRange
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("general_ratio"))
            HStack(spacing: theme.spacing.compact) {
                fixedWidth(
                    CreateText.format("general_ratio_description_part", ratio),
                    widest: "general_ratio_description_part"
                )
                Slider(
                    value: Binding(
                        get: { Double(ratio) },
                        set: { context.send(.setRatio(Int($0.rounded()))) }
                    ),
                    in: Double(range.lowerBound)...Double(range.upperBound),
                    step: 1
                )
                // Android 분량 막대처럼 글자색입니다.
                .tint(theme.colors.text)
                .disabled(!context.isEnabled)
                .accessibilityLabel(CreateText.text("general_ratio"))
                .accessibilityValue(
                    CreateText.format("general_ratio_value", ratio, GeneralStoryForm.ratioTotal - ratio)
                )
                fixedWidth(
                    CreateText.format("general_ratio_dialogue_part", GeneralStoryForm.ratioTotal - ratio),
                    widest: "general_ratio_dialogue_part"
                )
            }
            GeneralFieldHint(error: nil, hint: CreateText.text("general_ratio_description"))
        }
    }

    private func fixedWidth(_ text: String, widest key: String) -> some View {
        ZStack {
            Text(String(format: CreateText.text(key: key), 0)).hidden()
            Text(text).monospacedDigit()
        }
        .manyakTextStyle(theme.typography.bodyMedium)
        .foregroundStyle(theme.colors.text)
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// 반복 항목의 회색 머리 줄입니다. 이름 또는 순번, 순번/상한, 접기와 삭제를 둡니다.
struct GeneralItemHeader: View {
    @Environment(\.manyakTheme) private var theme
    let title: String
    let count: String
    let isExpanded: Bool
    let isEnabled: Bool
    let onToggle: () -> Void
    /// 지울 수 없는 항목이면 `nil`입니다.
    let onDelete: (() -> Void)?

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Text(title)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Text(count)
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtle)
            Spacer(minLength: 0)
            SupportingHeaderButton(
                label: CreateText.text(isExpanded ? "create_section_collapse" : "create_section_expand"),
                icon: isExpanded ? .angleUp : .angleDown,
                action: onToggle
            )
            if let onDelete {
                SupportingHeaderButton(label: CreateText.text("create_supporting_delete"), icon: nil, action: onDelete)
                    .disabled(!isEnabled)
                    .accessibilityLabel(CreateText.format("general_remove_named", title))
            }
        }
        .padding(.leading, theme.spacing.controlHorizontal)
        .padding(.trailing, theme.spacing.inline)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
    }
}

/// 둥근 회색 상자 안의 주의 문구입니다.
struct GeneralNotice: View {
    @Environment(\.manyakTheme) private var theme
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: theme.spacing.compact) {
            Image(ManyakIcon.alertCircle)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .accessibilityHidden(true)
            Text(text)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.component)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.card)
    }
}

extension GeneralImageSlot {
    /// 이 자리에 검수 사유를 붙이는 칸입니다. 스크롤도 이 칸으로 옮깁니다.
    var reviewTarget: GeneralFieldTarget {
        switch self {
        case .cover: GeneralFieldTarget(.cover)
        case .character(let id): .character(.characterImage, id)
        }
    }
}
