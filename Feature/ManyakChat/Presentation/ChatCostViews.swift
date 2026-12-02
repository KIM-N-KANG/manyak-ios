import Foundation
import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 비용 버튼과 비용 팝오버가 그리는 값입니다.
struct ChatCostSummary: Equatable {
    let cost: ChatTurnCost
    /// AI 응답 항목 옆의 모델 이름입니다. 모델을 모르면 없습니다.
    let modelName: String?
    let longResponse: Bool
    /// 방 위에 설정 시트가 열립니다. 팝오버가 떠 있으면 시트를 띄우지 못하므로 먼저 닫습니다.
    var isCovered = false
}

/// 이프 금액입니다. 적용가가 정가보다 작으면 정가에 취소선을 긋고 그 옆에 적용가를 둡니다.
///
/// VoiceOver는 적용가만 "N 이프"로 읽습니다. 적용가를 모르면 숫자 자리만 자리표시입니다.
struct ChatCostAmount: View {
    @Environment(\.manyakTheme) private var theme

    let full: Int?
    let applied: Int?
    var style: KeyPath<ManyakTypography, ManyakTextStyle> = \.labelSmall
    var color: KeyPath<ManyakColors, Color> = \.text

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            if let full, let applied, applied < full {
                Text(ManyakCreditAmount.formatted(full))
                    .monospacedDigit()
                    .strikethrough()
                    .manyakTextStyle(theme.typography[keyPath: style])
                    .foregroundStyle(theme.colors.textSubtlest)
            }
            ManyakCreditAmount(applied, style: style, color: color)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(applied.map { ChatText.credits(ManyakCreditAmount.formatted($0)) } ?? "")
    }
}

/// 전송 버튼 왼쪽의 비용 버튼입니다. 이번 턴에 쓸 이프를 보이고 누르면 항목별 비용을 팝오버로 엽니다. 바탕은 없습니다.
struct ChatCostButton: View {
    @Environment(\.manyakTheme) private var theme
    // `-debugChatCost YES`는 화면을 누를 도구 없이 팝오버를 캡처하도록 처음부터 엽니다.
    #if DEBUG
        @State private var isPresented = UserDefaults.standard.bool(forKey: "debugChatCost")
    #else
        @State private var isPresented = false
    #endif

    let summary: ChatCostSummary

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: theme.spacing.inline) {
                ChatCostAmount(full: summary.cost.full, applied: summary.cost.applied)
                Image(ManyakIcon.info)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconTiny, scaledLike: theme.typography.labelSmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, theme.spacing.compact)
            .frame(minHeight: theme.sizes.controlSmall)
        }
        // 정보 표시에 가까워 바탕 없이 두고 옆 작성 버튼과 높이만 맞춥니다.
        .buttonStyle(.manyakPressable(theme.shapes.pill))
        .accessibilityLabel(ChatText.costOpen)
        .accessibilityValue(summary.cost.applied.map { ChatText.credits(ManyakCreditAmount.formatted($0)) } ?? "")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ChatCostPanel(summary: summary)
                .presentationCompactAdaptation(.popover)
        }
        .onChange(of: summary.isCovered) { _, covered in
            if covered { isPresented = false }
        }
    }
}

/// "한 턴에 쓰는 이프" 팝오버입니다. AI 응답, 켠 경우 실시간 이미지, 구분선, 합계 순입니다.
private struct ChatCostPanel: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let summary: ChatCostSummary

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(ChatText.costTitle)
                .manyakTextStyle(theme.typography.bodyMediumStrong)
                .foregroundStyle(theme.colors.text)
            row(ChatText.costTurn, detail: modelDetail, item: summary.cost.turn)
            if let image = summary.cost.image {
                row(ChatText.realtimeImage, detail: nil, item: image)
            }
            Divider()
            HStack(alignment: .firstTextBaseline, spacing: theme.spacing.component) {
                Text(ChatText.costTotal)
                    .manyakTextStyle(theme.typography.bodyMediumStrong)
                    .foregroundStyle(theme.colors.text)
                Spacer(minLength: 0)
                ChatCostAmount(full: summary.cost.full, applied: summary.cost.applied, style: \.bodyMediumStrong)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(theme.spacing.gutter)
        // 접근성 크기에서는 고정 폭을 풀어 항목을 위아래로 쌓은 글이 한 글자씩 꺾이지 않게 합니다.
        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : theme.sizes.tourCardWidth)
    }

    private var modelDetail: String? {
        guard let name = summary.modelName else { return nil }
        return summary.longResponse ? ChatText.modelWithLongResponse(name) : name
    }

    private func row(_ label: String, detail: String?, item: ChatCostItem) -> some View {
        ChatAdaptiveStack(spacing: theme.spacing.component) {
            VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                ChatAdaptiveStack(spacing: theme.spacing.inline) {
                    Text(label)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.text)
                    if let detail {
                        Text(detail)
                            .manyakTextStyle(theme.typography.labelSmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
                if let trial = item.remainingTrial {
                    Text(trial.remaining.map(ChatText.trialRemaining) ?? ChatText.trialUnlimited)
                        .manyakTextStyle(theme.typography.labelSmall)
                        .foregroundStyle(theme.colors.textBrand)
                }
            }
            Spacer(minLength: 0)
            ChatCostAmount(full: item.full, applied: item.applied)
        }
        .accessibilityElement(children: .combine)
    }
}
