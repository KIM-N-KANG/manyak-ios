import ManyakDesignSystem
import SwiftUI

/// 간편 제작 세 단계의 진행 표시입니다. 지난 단계, 지금 단계, 남은 단계를 막대 색으로 구분하고 한 요소로 읽힙니다.
struct FunnelStepIndicator: View {
    static let stepCount = 3
    @Environment(\.manyakTheme) private var theme

    let current: Int
    let stepName: String

    var body: some View {
        HStack(spacing: theme.spacing.component) {
            ForEach(0..<Self.stepCount, id: \.self) { index in
                Capsule()
                    .fill(color(index))
                    .frame(height: theme.sizes.stepIndicatorHeight)
            }
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CreateText.format("create_step_progress", stepName, current + 1, Self.stepCount))
    }

    private func color(_ index: Int) -> Color {
        if index < current { return theme.colors.textDisabled }
        if index == current { return theme.colors.stepIndicatorActive }
        return theme.colors.border
    }
}

/// 헤더의 임시 저장 버튼입니다.
struct FunnelDraftSave {
    let status: DraftSaveState.Status
    let isEnabled: Bool
    let action: () -> Void
}

extension View {
    /// 간편 제작 화면의 헤더입니다. 뒤로 버튼 없이 가운데 제목과 오른쪽 임시 저장, 닫기를 둡니다.
    func funnelHeader(title: String, draftSave: FunnelDraftSave, onClose: @escaping () -> Void) -> some View {
        modifier(FunnelHeader(title: title, draftSave: draftSave, onClose: onClose))
    }
}

extension View {
    /// 간편 제작 화면의 시스템 내비게이션 바입니다. 뒤로 버튼 없이 가운데 제목과 오른쪽 임시 저장, 닫기를 둡니다.
    /// 제목과 버튼의 글꼴, 바탕과 터치 영역은 시스템이 줍니다.
    func funnelNavigationBar(
        title: String,
        draftSave: FunnelDraftSave,
        onClose: @escaping () -> Void
    ) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    FunnelDraftSaveButton(draftSave: draftSave)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    ManyakToolbarButton(
                        .close,
                        accessibilityName: CreateText.text("create_close_funnel"),
                        action: onClose
                    )
                }
            }
    }

    /// 다른 곳에서 먼저 저장했을 때의 확인입니다. 닫으면 서버 내용을 남기고, 저장하면 지금 입력으로 덮어씁니다.
    func funnelDraftConflictAlert(
        isPresented: Bool,
        onResolve: @escaping (_ overwrite: Bool) -> Void
    ) -> some View {
        alert(
            CreateText.text("general_editor_draft_conflict_title"),
            // 두 버튼이 선택을 보내고 Store가 충돌을 지워 닫습니다.
            isPresented: Binding(get: { isPresented }, set: { _ in })
        ) {
            Button(CreateText.text("general_editor_exit_close"), role: .cancel) { onResolve(false) }
            Button(CreateText.text("general_editor_draft_conflict_save"), role: .destructive) { onResolve(true) }
        } message: {
            Text(CreateText.text("general_editor_draft_conflict_description"))
        }
    }

    /// 앱이 백그라운드로 가면 알립니다. 다른 탭의 스택에 남아 보이지 않는 화면도 받습니다.
    func onEnterBackground(_ action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            action()
        }
    }
}

/// 임시 저장 버튼입니다. 저장하는 동안에는 같은 자리에 진행 표시를 둡니다.
/// 요청 중에는 같은 폭에 진행 표시를 겹쳐, 버튼 폭에 따라 정렬이 바뀌는 시스템 제목이 흔들리지 않게 합니다.
private struct FunnelDraftSaveButton: View {
    @Environment(\.manyakTheme) private var theme
    let draftSave: FunnelDraftSave

    var body: some View {
        let isSaving = draftSave.status == .saving
        Button(action: draftSave.action) {
            Text(CreateText.text("create_draft_save"))
                .foregroundStyle(draftSave.isEnabled ? theme.colors.text : theme.colors.textDisabled)
                .opacity(isSaving ? 0 : 1)
                .overlay {
                    if isSaving { ProgressView() }
                }
        }
        .font(nil)
        .lineHeight(nil)
        .tracking(0)
        .disabled(!draftSave.isEnabled)
    }
}

private struct FunnelHeader: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    let title: String
    let draftSave: FunnelDraftSave
    let onClose: () -> Void

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    FunnelDraftSaveButton(draftSave: draftSave)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onClose) {
                        Image(ManyakIcon.close)
                            .resizable()
                            .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                            .foregroundStyle(theme.colors.text)
                    }
                    .accessibilityLabel(CreateText.text("create_close_funnel"))
                }
            }
    }
}

/// 하단 버튼 하나입니다.
struct FunnelAction {
    let label: String
    var isLoading = false
    let action: () -> Void
}

/// 간편 제작 하단의 같은 폭 두 버튼입니다. 왼쪽 보조 버튼은 없을 수 있습니다.
struct FunnelFooter: View {
    @Environment(\.manyakTheme) private var theme

    let error: String?
    let secondary: FunnelAction?
    let primary: FunnelAction
    let isEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            if let error {
                Text(error)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textDanger)
            }
            HStack(spacing: theme.spacing.compact) {
                if let secondary {
                    ManyakButton(secondary.label, role: .neutral, fillsWidth: true, action: secondary.action)
                        .disabled(!isEnabled)
                }
                ManyakButton(primary.label, isInProgress: primary.isLoading, fillsWidth: true, action: primary.action)
                    .disabled(!isEnabled)
            }
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.top, error == nil ? 0 : theme.spacing.compact)
        .padding(.bottom, theme.spacing.gutter)
        .background(theme.colors.surface)
    }
}

/// 키워드 칩입니다. 선택 변화가 반응이라 눌림 덮개가 없습니다. 상한에 닿으면 고르지 않은 칩을 흐리게 막습니다.
/// 폭을 채우는 칩(추가 정보 추천)은 문구를 여러 줄로 다 보입니다.
struct KeywordChip: View {
    @Environment(\.manyakTheme) private var theme

    let label: String
    let isSelected: Bool
    let isEnabled: Bool
    var fillsWidth = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .manyakTextStyle(theme.typography.bodyMedium)
                .lineLimit(fillsWidth ? nil : 1)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
                .foregroundStyle(
                    isSelected ? theme.colors.textBrand : isEnabled ? theme.colors.text : theme.colors.textDisabled
                )
                .padding(.horizontal, theme.spacing.controlHorizontal)
                .padding(.vertical, theme.spacing.controlVertical)
                .frame(minHeight: theme.sizes.input)
                .background(
                    isSelected ? theme.colors.backgroundBrandSubtle : theme.colors.surfaceRaised,
                    in: theme.shapes.control
                )
                .overlay {
                    theme.shapes.control.strokeBorder(
                        isSelected ? theme.colors.borderBrand : theme.colors.border,
                        lineWidth: theme.sizes.borderWidth
                    )
                }
                .contentShape(theme.shapes.control)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// "키워드 추가", "인물 추가" 버튼입니다. 키워드 칩 모양에 채움과 `+` 아이콘을 둡니다.
struct KeywordAddButton: View {
    @Environment(\.manyakTheme) private var theme

    let label: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.inline) {
                Image(ManyakIcon.add)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                Text(label)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
            .overlay {
                theme.shapes.control.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
            }
            .contentShape(theme.shapes.control)
        }
        .buttonStyle(.manyakPressable(theme.shapes.control))
        .disabled(!isEnabled)
    }
}

/// 입력 묶음 제목입니다. 필수면 뒤에 위험색 `*`를 붙입니다.
struct KeywordSectionLabel: View {
    @Environment(\.manyakTheme) private var theme

    let text: String
    var isRequired = false

    var body: some View {
        (Text(text) + Text(isRequired ? " *" : "").foregroundStyle(theme.colors.textDanger))
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.text)
            .accessibilityAddTraits(.isHeader)
    }
}
