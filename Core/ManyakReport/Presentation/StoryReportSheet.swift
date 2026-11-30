import ManyakDesignSystem
import SwiftUI

extension View {
    /// 신고 상태가 열려 있으면 이 화면 위에 신고 시트를 띄웁니다.
    ///
    /// 소비 화면은 자기 Store의 신고 상태와 신고 Intent를 Store Intent로 감싸 보내는 콜백만 넘깁니다.
    /// 끌어내리기와 바깥 탭은 닫기로 보내고, 전송 중에는 시트가 그 조작을 막습니다.
    public func storyReportSheet(
        _ state: StoryReportState,
        send: @escaping (StoryReportIntent) -> Void
    ) -> some View {
        modifier(StoryReportSheetPresenter(state: state, send: send))
    }
}

private struct StoryReportSheetPresenter: ViewModifier {
    let state: StoryReportState
    let send: (StoryReportIntent) -> Void

    // 상태는 Store를 거쳐 늦게 바뀌므로 시스템 시트에는 바로 바뀌는 값을 줍니다.
    // 상태를 그대로 주면 끌어내린 직후 아직 열린 상태를 읽고 시트를 다시 띄울 수 있습니다.
    @State private var isPresented = false
    // 닫히는 동안에도 마지막 내용을 그려 시트가 빈 채로 내려가지 않게 합니다.
    @State private var shownForm: StoryReportState.Form?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                if let form = state.form ?? shownForm {
                    StoryReportSheet(form: form, canSubmit: state.canSubmit, send: send)
                }
            }
            // 끌어내린 뒤 닫기가 반영되기 전에 입력 변경이 늦게 와도 시트를 다시 띄우지 않도록 열림과 닫힘만 따릅니다.
            .onChange(of: state.isPresented, initial: true) { _, presented in
                isPresented = presented
            }
            .onChange(of: state.form) { _, form in
                if let form {
                    shownForm = form
                }
            }
            .onChange(of: isPresented) { _, isPresented in
                if !isPresented, state.isPresented {
                    send(.close)
                }
            }
    }
}

/// 신고 시트의 내용입니다. 위쪽 막대에 제목, 닫기, 신고하기를 두고 본문은 설명, 사유, 선택 상세 순서입니다.
struct StoryReportSheet: View {
    @Environment(\.manyakTheme) private var theme

    let form: StoryReportState.Form
    let canSubmit: Bool
    let send: (StoryReportIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "story_report_description", bundle: .module))
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, theme.spacing.block)
            VStack(spacing: 0) {
                ForEach(StoryReportReason.allCases, id: \.self) { reason in
                    StoryReportReasonRow(reason: reason, isSelected: form.reason == reason) {
                        send(.selectReason(reason))
                    }
                }
            }
            .disabled(form.isSending)
            .padding(.bottom, theme.spacing.section)
            StoryReportDetailField(
                detail: form.detail,
                detailLength: form.detailLength,
                isEnabled: !form.isSending
            ) { send(.changeDetail($0)) }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if form.isSending {
                    ManyakProgressView(controlSize: .regular)
                        .accessibilityLabel(String(localized: "story_report_submit", bundle: .module))
                } else {
                    // 신고는 되돌릴 수 없는 확인이라 시스템 확인 버튼을 위험 색으로 칠합니다.
                    Button(role: .confirm) {
                        send(.submit)
                    } label: {
                        Label(String(localized: "story_report_submit", bundle: .module), systemImage: "checkmark")
                    }
                    .tint(theme.colors.backgroundDangerBold)
                    .disabled(!canSubmit)
                }
            }
        }
        .manyakSheetContent(
            title: String(localized: "story_report_title", bundle: .module),
            isLocked: form.isSending
        ) { send(.close) }
        .onAppear { send(.sheetAppeared) }
    }
}

/// 사유 하나의 행입니다. 행 전체를 눌러 고르고 선택 표시가 눌림 반응을 맡습니다.
private struct StoryReportReasonRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let reason: StoryReportReason
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.compact) {
                radio
                Text(reason.label)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: theme.sizes.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var radio: some View {
        // 시스템 시트 바탕 위에서 border는 다크 모드에서 거의 보이지 않아 입력 경계 색을 씁니다.
        let color = isSelected ? (isEnabled ? theme.colors.brand : theme.colors.textDisabled) : theme.colors.borderInput
        return Circle()
            .strokeBorder(color, lineWidth: theme.sizes.selectionBorderWidth)
            .overlay {
                if isSelected {
                    Circle()
                        .fill(color)
                        .padding(theme.spacing.inline)
                }
            }
            .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
            .accessibilityHidden(true)
    }
}

extension StoryReportReason {
    fileprivate var label: String {
        switch self {
        case .spam: String(localized: "story_report_reason_spam", bundle: .module)
        case .inappropriate: String(localized: "story_report_reason_inappropriate", bundle: .module)
        case .etc: String(localized: "story_report_reason_etc", bundle: .module)
        }
    }
}
