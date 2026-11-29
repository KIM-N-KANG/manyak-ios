import Foundation
import ManyakDesignSystem
import SwiftUI

/// 두 로그인 버튼 위의 가입 혜택 배지입니다. 어느 제공자로 가입해도 받으므로 특정 버튼을 가리키지 않습니다.
///
/// 바탕은 배경 그림을 흐리게 비추는 재질이고 천천히 떠올랐다 내려앉습니다. 보상을 아직 받지 못했으면 자리표시 숫자가
/// 골격과 같은 맥박으로 깜빡입니다. 동작 줄이기에서는 둘 다 멈춥니다.
struct SignupBenefitBadge: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isLifted = false
    @State private var isDimmed = false

    /// 서버 정책의 가입 보상입니다. 아직 받지 못했으면 `nil`입니다.
    let reward: Int?

    var body: some View {
        // 수치 자리에 마크를 끼우려고 서식을 채우기 전의 원문을 읽습니다.
        let sentence = Bundle.module.localizedString(forKey: "login_signup_benefit", value: nil, table: nil)
        let parts = sentence.components(separatedBy: amountSlot)
        let prefix = parts.first ?? ""
        let suffix = parts.count > 1 ? parts[1] : ""
        // 한 줄에 들어가지 않는 큰 글자에서는 조각마다 줄을 바꿔 단어와 수치가 중간에서 끊기지 않게 합니다.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                text(prefix)
                amount
                text(suffix)
            }
            .fixedSize()
            .badgeBackground(theme.shapes.pill, theme: theme)
            VStack(spacing: theme.spacing.hairline) {
                text(prefix.trimmingCharacters(in: .whitespaces))
                amount
                text(suffix.trimmingCharacters(in: .whitespaces))
            }
            .multilineTextAlignment(.center)
            .badgeBackground(theme.shapes.overlay, theme: theme)
        }
        .offset(y: isLifted && !reduceMotion ? -theme.sizes.floatingBadgeLift : 0)
        // 문장을 세 조각으로 나눠 그리므로 VoiceOver가 한 문장으로 읽게 묶습니다.
        // 보상을 받기 전의 자리표시 숫자는 실제 값이 아니므로 읽지 않습니다.
        .accessibilityElement(children: .combine)
        .accessibilityHidden(reward == nil)
        .onAppear {
            let float = Double(theme.motion.floatingBadgeMillis) / 1000
            withAnimation(.easeInOut(duration: float).repeatForever(autoreverses: true)) {
                isLifted = true
            }
            let pulse = Double(theme.motion.skeletonPulseMillis) / 1000
            withAnimation(.easeInOut(duration: pulse).repeatForever(autoreverses: true)) {
                isDimmed = true
            }
        }
    }

    private func text(_ part: String) -> some View {
        Text(part)
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.text)
    }

    /// 다른 이프 수치처럼 수치 바로 앞에 이프 마크를 두고 수치만 강조색으로 씁니다.
    private var amount: some View {
        let style = theme.typography.bodyMediumStrong
        let markSize = style.metrics(for: dynamicTypeSize).size
        let format = Bundle.module.localizedString(forKey: "login_signup_benefit_value", value: nil, table: nil)
        let value = String(format: format, amountText)
        return HStack(spacing: theme.spacing.inline) {
            Image(ManyakIcon.ifCreditMark)
                .resizable()
                .frame(width: markSize, height: markSize)
            Text(value)
                .manyakTextStyle(style)
                .foregroundStyle(theme.colors.textBrand)
                .fixedSize()
        }
        .opacity(reward == nil && isDimmed && !reduceMotion ? pendingOpacity : 1)
    }

    /// 구분자는 기기 지역이 아니라 한국어로 고정합니다. 문구가 한국어뿐이라 숫자만 다른 규칙으로 끊기지 않게 합니다.
    private var amountText: String {
        guard let reward else { return amountPlaceholder }
        return reward.formatted(.number.locale(Locale(identifier: "ko_KR")))
    }
}

extension View {
    /// `background(_:in:)`로 재질을 주면 SwiftUI가 글자에 비침 효과를 입혀 토큰 색이 바탕에 묻히므로 바탕만 따로 그립니다.
    fileprivate func badgeBackground(_ shape: some Shape, theme: ManyakTheme) -> some View {
        padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.compact)
            .background {
                shape.fill(.ultraThinMaterial)
            }
    }
}

/// 문구의 수치 자리입니다. 화면은 이 자리를 기준으로 문장을 나눠 마크와 수치를 끼웁니다.
private let amountSlot = "%@"
/// 값을 아직 모를 때 수치 자리를 채우는 표시입니다. 대체 수치가 아닙니다.
private let amountPlaceholder = "000"
/// 골격 맥박의 어두운 끝 불투명도입니다.
private let pendingOpacity: Double = 0.5
