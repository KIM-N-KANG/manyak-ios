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

/// 이프 금액입니다. 이프 마크, 적용가가 정가보다 작으면 취소선을 그은 정가, "N 이프" 순입니다.
///
/// 마크는 옆 글자 크기를 따릅니다. VoiceOver는 적용가만 "N 이프"로 읽습니다. 적용가를 모르면 숫자 자리만
/// 자리표시를 두고 골격과 같은 맥박을 얹습니다.
struct ChatCostAmount: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let full: Int?
    let applied: Int?
    var style: KeyPath<ManyakTypography, ManyakTextStyle> = \.bodySmall
    var color: KeyPath<ManyakColors, Color> = \.textSubtle
    /// 항목별 금액처럼 숫자만 둘 자리에서는 마크를 뺍니다.
    var showsMark = true

    /// 값을 모를 때 숫자 자리를 채우는 표시입니다. 대체 수치가 아닙니다.
    private static let placeholder = "000"

    var body: some View {
        let textStyle = theme.typography[keyPath: style]
        let markSide = textStyle.metrics(for: dynamicTypeSize).size
        HStack(spacing: theme.spacing.inline) {
            if showsMark {
                Image(ManyakIcon.ifCreditMark)
                    .resizable()
                    .frame(width: markSide, height: markSide)
            }
            if let full, let applied, applied < full {
                Text(ManyakCreditAmount.formatted(full))
                    .monospacedDigit()
                    .strikethrough()
                    .foregroundStyle(theme.colors.textSubtlest)
            }
            if let applied {
                Text(ChatText.credits(ManyakCreditAmount.formatted(applied)))
                    .monospacedDigit()
            } else {
                Text(ChatText.credits(Self.placeholder))
                    .monospacedDigit()
                    .manyakSkeletonPulse()
            }
        }
        .manyakTextStyle(textStyle)
        .foregroundStyle(theme.colors[keyPath: color])
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(applied.map { ChatText.credits(ManyakCreditAmount.formatted($0)) } ?? "")
    }
}

/// 모델과 실시간 이미지 옆의 이프 배지입니다. 묶음 상자 바탕보다 한 단계 밝은 알약 위에 금액을 둡니다.
struct ChatCostBadge: View {
    @Environment(\.manyakTheme) private var theme

    let item: ChatCostItem

    var body: some View {
        ChatCostAmount(full: item.full, applied: item.applied)
            .padding(.horizontal, theme.spacing.compact)
            .padding(.vertical, theme.spacing.hairline)
            .background(theme.colors.backgroundOnNeutral, in: theme.shapes.pill)
    }
}

/// 전송 버튼 왼쪽의 비용 버튼입니다. 이번 턴에 쓸 이프를 보이고 누르면 항목별 비용을 팝오버로 엽니다. 바탕은 없습니다.
///
/// 보이는 글자 줄은 작게 두고 누르는 영역만 옆 작성 버튼 높이까지 넓힙니다.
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
                    .manyakIconFrame(theme.sizes.iconTiny, scaledLike: theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, theme.spacing.dense)
            .padding(.vertical, theme.spacing.inline)
            .frame(minHeight: theme.sizes.controlSmall)
        }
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
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            Text(ChatText.costTitle)
                .manyakTextStyle(theme.typography.bodyMediumStrong)
                .foregroundStyle(theme.colors.text)
            row(ChatText.costTurn, detail: modelDetail, item: summary.cost.turn)
            if let image = summary.cost.image {
                row(ChatText.realtimeImage, detail: nil, item: image)
            }
            Divider()
            ChatAdaptiveStack(spacing: theme.spacing.component) {
                Text(ChatText.costTotal)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.text)
                Spacer(minLength: 0)
                ChatCostAmount(
                    full: summary.cost.full,
                    applied: summary.cost.applied,
                    style: \.bodyLargeStrong,
                    color: \.text
                )
            }
            .accessibilityElement(children: .combine)
        }
        .padding(theme.spacing.gutter)
        // 접근성 크기에서는 고정 폭을 풀어 항목을 위아래로 쌓은 글이 한 글자씩 꺾이지 않게 합니다.
        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : theme.sizes.popoverWidth)
    }

    private var modelDetail: String? {
        guard let name = summary.modelName else { return nil }
        return summary.longResponse ? ChatText.modelWithLongResponse(name) : name
    }

    private func row(_ label: String, detail: String?, item: ChatCostItem) -> some View {
        ChatAdaptiveStack(spacing: theme.spacing.component) {
            VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                ChatAdaptiveStack(spacing: theme.spacing.dense) {
                    Text(label)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.text)
                    if let detail {
                        Text(detail)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtle)
                            .lineLimit(1)
                    }
                }
                if let trial = item.remainingTrial {
                    Text(trial.remaining.map(ChatText.trialRemaining) ?? ChatText.trialUnlimited)
                        .manyakTextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.textBrand)
                }
            }
            Spacer(minLength: 0)
            ChatCostAmount(
                full: item.full,
                applied: item.applied,
                style: \.bodyMedium,
                color: \.text,
                showsMark: false
            )
        }
        .accessibilityElement(children: .combine)
    }
}
