import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 간편 제작의 추가 정보 단계입니다. 고른 스토리라인 아래에 추천, 자유 입력, 화풍과 공개 범위를 받습니다.
///
/// 헤더는 시스템 내비게이션 바에 닫기 버튼과 제목을 두고, 비용과 하단 버튼은 시스템 하단 막대에 둡니다. 하단 막대는
/// 키보드를 따라 올라오지 않고 키보드가 열린 동안 숨습니다.
public struct AdditionalInfoScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakToast) private var toast
    @State private var store: AdditionalInfoStore
    @State private var isStorylineExpanded = false
    @FocusState private var focusedInput: AnyHashable?
    /// 사라지는 중인 행입니다. 퇴장하는 동안 입력과 삭제를 막습니다.
    @State private var removingInputs: Set<Int> = []
    private let onReturnToStoryline: () -> Void
    private let onComplete: (String) -> Void
    private let onOpenCreditCharge: () -> Void
    private let onClose: () -> Void

    /// - Parameter onOpenCreditCharge: 이프 부족 시트에서 초안을 남기고 떠났습니다. 퍼널을 걷고 제작 탭 루트 위에
    ///   이프 충전을 엽니다.
    public init(
        store: AdditionalInfoStore,
        onReturnToStoryline: @escaping () -> Void,
        onComplete: @escaping (String) -> Void,
        onOpenCreditCharge: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.onReturnToStoryline = onReturnToStoryline
        self.onComplete = onComplete
        self.onOpenCreditCharge = onOpenCreditCharge
        self.onClose = onClose
    }

    public var body: some View {
        let state = store.state
        VStack(spacing: 0) {
            switch state.phase {
            case .restoring:
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                ManyakFormScrollView {
                    content(state)
                } bar: {
                    footer(state)
                }
                #if DEBUG
                    // 아래쪽 화풍 칸을 누르기 도구 없이 캡처하도록 `-debugScrollAtEnd YES`면 끝까지 내려 엽니다.
                    .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "debugScrollAtEnd") ? .bottom : nil)
                #endif
                .funnelHeaderBar {
                    FunnelStepIndicator(current: 2, stepName: CreateText.text("create_step_additional_info"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surface)
        .funnelNavigationBar(
            title: CreateText.text("create_title"),
            draftSave: FunnelDraftSave(status: state.draftSave.status, isEnabled: store.canSaveDraft) {
                store.send(.saveDraft)
            }
        ) { store.send(.close) }
        .funnelDraftConflictAlert(isPresented: state.draftSave.conflictVersion != nil && !state.shortage.isPresented) {
            store.send(.resolveDraftConflict(overwrite: $0))
        }
        .createExitConfirmation(
            warning: store.exitWarning,
            prompt: state.exitPrompt,
            onDismiss: { store.send(.dismissClose) },
            onLeave: { store.send(.confirmClose) }
        )
        .onEnterBackground { store.send(.enteredBackground) }
        .manyakConfirmationAlert(
            CreateText.text("create_reselect_warning_title"),
            isPresented: Binding(
                get: { store.state.isReselectConfirmationPresented },
                set: { if !$0 { store.send(.dismissReselect) } }
            ),
            message: CreateText.text("create_reselect_warning_description"),
            confirmLabel: CreateText.text("create_reselect_warning_confirm"),
            isDestructive: true
        ) {
            store.send(.confirmReselect)
        }
        .manyakCreditShortageSheet(
            ManyakCreditShortageSheetModel(
                isPresented: state.shortage.isPresented,
                showsAttendance: state.shortage.sheet?.showsAttendance ?? false,
                isClaimingAttendance: state.shortage.sheet?.phase == .claimingAttendance,
                isCharging: state.shortage.sheet?.phase == .charging
            ),
            onCharge: { store.send(.shortage(.charge)) },
            onClaimAttendance: { store.send(.shortage(.claimAttendance)) },
            onClose: { store.send(.shortage(.close)) }
        )
        .manyakOnExternalEntry { store.send(.dismissForExternalEntry) }
        .createTutorial(store.tutorial, screen: state.tutorialScreen)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .returnToStoryline: onReturnToStoryline()
                case .complete(let draftId): onComplete(draftId)
                case .completionFailed: toast?.show(CreateText.text("create_completion_error"))
                case .draftNotice(let notice): toast?.show(notice.text)
                case .close: onClose()
                case .openCreditCharge: onOpenCreditCharge()
                case .attendance(let outcome): toast?.show(outcome.message)
                }
            }
        }
    }

    private func content(_ state: AdditionalInfoState) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.section) {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                Text(CreateText.text("create_additional_title"))
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                Text(CreateText.text("create_additional_description"))
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            SelectedStorylineBox(text: state.storyline, isExpanded: $isStorylineExpanded)
            if !state.recommendations.isEmpty {
                recommendations(state)
            }
            inputs(state)
            ArtStyleSection(state: state) { store.send($0) }
            visibility(state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter)
    }

    private func recommendations(_ state: AdditionalInfoState) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("create_additional_recommended_label"))
            ForEach(Array(state.recommendations.enumerated()), id: \.offset) { _, text in
                KeywordChip(
                    label: text,
                    isSelected: state.selectedRecommendations.contains(text),
                    isEnabled: true,
                    fillsWidth: true
                ) { store.send(.toggleRecommendation(text)) }
            }
        }
    }

    private func inputs(_ state: AdditionalInfoState) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            (Text(CreateText.text("create_additional_label"))
                + Text(verbatim: " ")
                + Text(CreateText.format("create_additional_max_count", AdditionalInfoState.maxInputCount))
                .foregroundStyle(theme.colors.textSubtle))
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(state.inputs.enumerated()), id: \.element.id) { position, input in
                inputRow(input, position: position, state: state)
                    .manyakFormRevealTarget(input.id)
                    .transition(.opacity)
            }
            KeywordAddButton(label: CreateText.text("create_add_info"), isEnabled: state.canAddInput) {
                store.send(.addInput)
            }
            .frame(maxWidth: .infinity)
        }
        // 행을 더하면 초점은 그대로 두고, 새 행이 가렸을 때만 보이게 스크롤합니다.
        .manyakFormRevealsAddedItem(state.inputs.map(\.id))
        .animation(.easeOut(duration: Double(theme.motion.elementExitMillis) / 1000), value: state.inputs.map(\.id))
    }

    private func inputRow(
        _ input: AdditionalInfoState.Input,
        position: Int,
        state: AdditionalInfoState
    ) -> some View {
        let number = position + 1
        let placeholders = AdditionalInfoState.maxInputCount
        return HStack(alignment: .center, spacing: theme.spacing.inline) {
            ManyakFormTextField(
                label: CreateText.format("create_additional_input_description", number),
                text: input.text,
                placeholder: CreateText.text(key: "create_additional_placeholders_\(position % placeholders)"),
                counter: CreateText.format(
                    "general_item_count",
                    input.text.count,
                    AdditionalInfoState.maxInputLength
                ),
                isEnabled: !removingInputs.contains(input.id),
                options: ManyakFormTextField.Options(isSingleLine: false),
                limited: { String($0.prefix(AdditionalInfoState.maxInputLength)) },
                onChange: { store.send(.editInput(id: input.id, text: $0)) },
                hidesLabel: true,
                focus: ManyakFormTextField.Focus($focusedInput, id: input.id)
            )
            Button {
                remove(input.id, from: state)
            } label: {
                Image(ManyakIcon.close)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .frame(minWidth: theme.sizes.input, minHeight: theme.sizes.input)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(removingInputs.contains(input.id))
            .accessibilityLabel(CreateText.format("create_additional_delete_description", number))
        }
    }

    /// 지울 칸에 초점이 있으면 다음 칸, 없으면 이전 칸으로 먼저 옮깁니다. 마지막 칸이면 키보드를 닫습니다.
    private func remove(_ id: Int, from state: AdditionalInfoState) {
        if focusedInput == AnyHashable(id), let index = state.inputs.firstIndex(where: { $0.id == id }) {
            let neighbor =
                state.inputs.indices.contains(index + 1)
                ? state.inputs[index + 1] : state.inputs.indices.contains(index - 1) ? state.inputs[index - 1] : nil
            focusedInput = neighbor.map { AnyHashable($0.id) }
        }
        removingInputs.insert(id)
        store.send(.removeInput(id: id))
    }

    private func visibility(_ state: AdditionalInfoState) -> some View {
        Toggle(isOn: Binding(get: { state.isPublic }, set: { store.send(.setPublic($0)) })) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(CreateText.text("general_visibility"))
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.text)
                Text(CreateText.text("general_visibility_hint"))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
        .tint(theme.colors.backgroundBrandBold)
    }

    private func footer(_ state: AdditionalInfoState) -> some View {
        // 접근성 글자 크기에서는 버튼 문구가 몇 글자씩 꺾이지 않게 세로로 쌓습니다.
        let buttons =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        return VStack(alignment: .leading, spacing: theme.spacing.compact) {
            CompletionCostRow(cost: store.completionCost)
            if state.showsArtStyleRequired {
                Text(CreateText.text("create_error_select_art_style"))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textDanger)
            }
            buttons {
                ManyakButton(CreateText.text("create_cta_reselect_storyline"), role: .neutral, fillsWidth: true) {
                    store.send(.reselect)
                }
                ManyakButton(
                    CreateText.text("create_cta_complete_story"),
                    isInProgress: state.isSubmitting,
                    fillsWidth: true
                ) {
                    store.send(.complete)
                }
            }
        }
    }
}

/// 고른 스토리라인입니다. 처음에는 한 줄로 접고 길이와 관계없이 더보기와 접기를 늘 둡니다.
///
/// 상자 높이는 줄 수를 바꾼 숨긴 본문이 정하고, 보이는 본문은 그 칸에 잘려 드러납니다. 보이는 본문의 줄 수를 같은
/// 애니메이션에서 바꾸면 옛 글과 새 글이 겹쳐 흐려지므로, 펼 때는 움직이기 전에 전문으로 바꾸고 접을 때는 다 접힌
/// 뒤에 한 줄 말줄임으로 바꿉니다. 문구 줄은 상자 아래 가장자리에 붙어 함께 움직입니다.
private struct SelectedStorylineBox: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    @Binding var isExpanded: Bool
    @State private var isCollapsing = false
    @State private var collapseCount = 0

    var body: some View {
        VStack(spacing: theme.spacing.compact) {
            ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                .lineLimit(isExpanded ? nil : 1)
                .hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .topLeading) {
                    ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(isExpanded || isCollapsing ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .animation(nil, value: isExpanded || isCollapsing)
                }
                .clipped()
            Button(action: toggle) {
                ExpandToggleLabel(
                    expandTitle: CreateText.text("create_additional_expand"),
                    collapseTitle: CreateText.text("create_additional_collapse"),
                    isExpanded: isExpanded,
                    style: theme.typography.bodyMedium,
                    iconSize: theme.sizes.iconSmall
                )
                .foregroundStyle(theme.colors.textSubtle)
                .padding(.horizontal, theme.spacing.compact)
                .frame(minHeight: theme.sizes.input)
            }
            .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, theme.spacing.component)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.card)
        #if DEBUG
            // 누르기 도구 없이 여닫는 움직임을 녹화하도록 실행 인자 `-debugToggleStoryline YES`면 2초마다 여닫습니다.
            .task {
                guard UserDefaults.standard.bool(forKey: "debugToggleStoryline") else { return }
                for _ in 0..<4 {
                    try? await Task.sleep(for: .seconds(2))
                    toggle()
                }
            }
        #endif
    }

    private func toggle() {
        guard !reduceMotion else {
            isExpanded.toggle()
            return
        }
        guard isExpanded else {
            withAnimation(theme.motion.expand) { isExpanded = true }
            return
        }
        // 접는 도중 다시 펴고 접으면 앞 접기의 완료가 늦게 와도 지금 접기를 끝내지 않게 차례를 셉니다.
        collapseCount += 1
        let collapse = collapseCount
        isCollapsing = true
        withAnimation(theme.motion.expand) {
            isExpanded = false
        } completion: {
            if collapse == collapseCount { isCollapsing = false }
        }
    }
}

/// 이미지 스타일 3열 격자입니다. 받는 동안 골격 칸 여섯 개, 실패하면 안내와 다시 불러오기를 둡니다.
private struct ArtStyleSection: View {
    @Environment(\.manyakTheme) private var theme
    let state: AdditionalInfoState
    let onIntent: (AdditionalInfoIntent) -> Void

    private static let columnCount = 3
    private static let skeletonCount = 6

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            KeywordSectionLabel(text: CreateText.text("create_art_style_label"), isRequired: true)
            switch state.artStyles {
            case .loading:
                grid {
                    ForEach(0..<Self.skeletonCount, id: \.self) { _ in
                        ManyakSkeleton {
                            // 칸이 고른 테두리 자리를 바깥에 비워 두므로 같은 만큼 들입니다.
                            ManyakSkeletonBlock(shape: theme.shapes.card)
                                .aspectRatio(3 / 4, contentMode: .fit)
                                .padding(theme.sizes.selectionBorderWidth)
                        }
                    }
                }
                .accessibilityHidden(true)
            case .failed:
                ManyakLoadFailedView(
                    message: CreateText.text("create_art_style_load_failed"),
                    retryTitle: CreateText.text("create_tags_reload")
                ) { onIntent(.retryArtStyles) }
                .frame(maxWidth: .infinity)
            case .loaded(let styles):
                grid {
                    ForEach(styles) { style in
                        ArtStyleCell(style: style, isSelected: state.artStyle == style.code) {
                            onIntent(.selectArtStyle(style.code))
                        }
                    }
                }
            }
        }
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: theme.spacing.compact),
                count: Self.columnCount
            ),
            spacing: theme.spacing.compact,
            content: content
        )
    }
}

/// 화풍 한 칸입니다. 3:4 미리보기 아래 가운데에 이름 알약을 두고 고르면 바깥 테두리를 채웁니다.
private struct ArtStyleCell: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: ArtStyle
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .background(theme.colors.backgroundNeutral)
                .overlay {
                    if style.previewImageURL == nil {
                        Image(ManyakIcon.manyakSymbol)
                            .resizable()
                            .scaledToFit()
                            .frame(width: theme.sizes.placeholderSymbol)
                            .foregroundStyle(theme.colors.textDisabled)
                    } else {
                        ManyakRemoteImage(url: style.previewImageURL)
                    }
                }
                .overlay(alignment: .bottom) {
                    Text(style.name)
                        .manyakTextStyle(theme.typography.labelSmall)
                        .foregroundStyle(theme.colors.textOnImage)
                        .lineLimit(1)
                        .padding(.horizontal, theme.spacing.compact)
                        .padding(.vertical, theme.spacing.hairline)
                        .background(theme.colors.backgroundOnImageDark, in: theme.shapes.pill)
                        .padding(theme.spacing.compact)
                        .dynamicTypeSize(...ManyakStoryBadgeScale.coverBadgeMaximum)
                }
                .clipShape(theme.shapes.card)
                .overlay { theme.shapes.card.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
                .padding(theme.sizes.selectionBorderWidth)
                .overlay {
                    RoundedRectangle(
                        cornerRadius: theme.shapes.card.cornerSize.width + theme.sizes.selectionBorderWidth,
                        style: .continuous
                    )
                    .strokeBorder(theme.colors.borderBrand, lineWidth: theme.sizes.selectionBorderWidth)
                    .opacity(isSelected ? 1 : 0)
                }
                .animation(
                    reduceMotion ? nil : .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000),
                    value: isSelected
                )
                .contentShape(theme.shapes.card)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// 하단 막대 맨 위의 스토리 완성 비용입니다. Android처럼 40pt 높이에 이프 마크, 체험이면 취소선 정가, 금액 순으로 둡니다.
/// 체험이 남았으면 정가에 취소선을 긋고 0 이프를 보입니다.
private struct CompletionCostRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let cost: StoryCompletionCost?

    var body: some View {
        // 접근성 글자 크기에서는 이름과 금액을 두 줄로 나눠 금액이 낱글자로 꺾이지 않게 합니다.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.inline))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        layout {
            Text(CreateText.text("create_completion_credit_cost_label"))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: theme.spacing.compact)
            }
            amounts
        }
        .frame(maxWidth: .infinity, minHeight: theme.sizes.input, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? theme.spacing.compact : 0)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
        .accessibilityElement(children: .combine)
    }

    private var amounts: some View {
        let style = theme.typography.bodyMediumStrong
        return HStack(spacing: theme.spacing.inline) {
            ManyakCreditMark(sizedLike: style)
            if let cost {
                if cost.isFree {
                    Text(amount(cost.price))
                        .strikethrough()
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .accessibilityHidden(true)
                }
                Text(amount(cost.isFree ? 0 : cost.price))
                    .manyakTextStyle(style)
                    .foregroundStyle(theme.colors.text)
            } else {
                Text(amount(0))
                    .manyakTextStyle(style)
                    .redacted(reason: .placeholder)
                    .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func amount(_ value: Int) -> String {
        CreateText.format("create_completion_credit_cost_amount", ManyakCreditAmount.formatted(value))
    }
}
