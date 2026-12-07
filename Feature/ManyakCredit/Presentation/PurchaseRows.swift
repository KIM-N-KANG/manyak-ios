import ManyakDesignSystem
import SwiftUI

/// 구매 탭의 행입니다. 적립을 기다리는 동안의 확인 상자, 상품 상자와 구매 전 안내 순입니다.
///
/// 상품 이름은 App Store 이름이 아니라 서버의 기본 이프와 보너스 이프로 그리고, 가격은 App Store 표시 가격입니다.
struct PurchaseRows: View {
    @Environment(\.manyakTheme) private var theme

    let offers: CreditOfferList
    let progress: PurchaseProgress
    let stateHeight: CGFloat
    let onPurchase: (String) -> Void
    let onRetry: () -> Void

    var body: some View {
        switch offers {
        case .loading:
            box { OfferSkeleton() }
        case .failed:
            ManyakLoadFailedView(
                message: String(localized: "credit_purchase_load_failed", bundle: .module),
                onRetry: onRetry
            )
            .manyakStateRow(height: stateHeight)
        case .loaded(let offers):
            if case .crediting = progress {
                box { CreditingStatus() }
            }
            box {
                VStack(spacing: 0) {
                    ForEach(Array(offers.enumerated()), id: \.element.id) { index, offer in
                        if index > 0 {
                            Divider()
                        }
                        OfferRow(offer: offer, progress: progress) { onPurchase(offer.id) }
                    }
                }
            }
            PurchaseTerms()
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.gutter)
                .padding(.bottom, theme.spacing.screenBottom)
                .manyakPlainRow()
        }
    }

    /// 출석 상자와 같은 회색 상자입니다.
    private func box(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(.horizontal, theme.spacing.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.gutter)
            .manyakPlainRow()
    }
}

/// 상품 한 줄입니다. 왼쪽은 이프 마크와 기본 이프, 보너스가 있으면 그 아래 보너스 이프, 오른쪽은 가격 버튼입니다.
/// 접근성 글자 크기에서는 수량과 가격이 한 줄에 들어가지 않아 가격 버튼을 수량 아래에 둡니다.
private struct OfferRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let offer: CreditOffer
    let progress: PurchaseProgress
    let onPurchase: () -> Void

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.gutter))
        layout {
            // VoiceOver는 가격 버튼 하나로 수량과 가격을 함께 읽어, 버튼만 탐색해도 무엇을 사는지 알 수 있게 합니다.
            OfferAmount(product: offer.product)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            ManyakButton(
                offer.displayPrice,
                isInProgress: progress == .paying(productID: offer.id),
                controlSize: .small,
                action: onPurchase
            )
            .disabled(progress.isBusy)
            .accessibilityLabel(accessibilityLabel)
        }
        .padding(.vertical, theme.spacing.compact)
    }

    private var accessibilityLabel: String {
        let product = offer.product
        var parts = [OfferAmount.base(product.baseCredits)]
        if product.bonusCredits > 0 {
            parts.append(OfferAmount.bonus(product.bonusCredits))
        }
        parts.append(offer.displayPrice)
        return parts.joined(separator: ", ")
    }
}

private struct OfferAmount: View {
    @Environment(\.manyakTheme) private var theme

    let product: CreditProduct

    var body: some View {
        let style = theme.typography.bodyLargeStrong
        // 마크는 기본 이프 줄의 가운데에 두고, 보너스는 기본 이프 숫자의 시작선에 맞춥니다.
        VStack(alignment: .amountStart, spacing: theme.spacing.hairline) {
            HStack(spacing: theme.spacing.inline) {
                ManyakCreditMark(sizedLike: style)
                Text(Self.base(product.baseCredits))
                    .monospacedDigit()
                    .manyakTextStyle(style)
                    .foregroundStyle(theme.colors.text)
                    .alignmentGuide(.amountStart) { $0[.leading] }
            }
            if product.bonusCredits > 0 {
                Text(Self.bonus(product.bonusCredits))
                    .monospacedDigit()
                    .manyakTextStyle(theme.typography.bodyMediumStrong)
                    .foregroundStyle(theme.colors.textBrand)
                    .alignmentGuide(.amountStart) { $0[.leading] }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    static func base(_ credits: Int) -> String {
        String(
            format: String(localized: "credit_purchase_base", bundle: .module),
            ManyakCreditAmount.formatted(credits)
        )
    }

    static func bonus(_ credits: Int) -> String {
        String(
            format: String(localized: "credit_purchase_bonus", bundle: .module),
            ManyakCreditAmount.formatted(credits)
        )
    }
}

/// 상품 행과 같은 자리의 골격입니다.
private struct OfferSkeleton: View {
    @Environment(\.manyakTheme) private var theme
    private static let rowCount = 6

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<Self.rowCount, id: \.self) { index in
                if index > 0 {
                    Divider()
                }
                ManyakSkeleton {
                    HStack(spacing: theme.spacing.gutter) {
                        Text(verbatim: "0,000 이프")
                            .manyakTextStyle(theme.typography.bodyLargeStrong)
                            .manyakSkeletonPlaceholder()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: "₩00,000")
                            .manyakTextStyle(theme.typography.labelLarge)
                            .manyakSkeletonPlaceholder()
                    }
                    .padding(.vertical, theme.spacing.gutter)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 결제를 마치고 서버 적립을 기다리는 동안의 안내입니다.
private struct CreditingStatus: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            ManyakProgressView(controlSize: .small)
            VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                Text(String(localized: "credit_purchase_crediting_title", bundle: .module))
                    .manyakTextStyle(theme.typography.bodyMediumStrong)
                    .foregroundStyle(theme.colors.text)
                Text(String(localized: "credit_purchase_crediting_body", bundle: .module))
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, theme.spacing.gutter)
        .accessibilityElement(children: .combine)
    }
}

/// 구매 전 안내입니다. 약관의 환불과 이용 조건을 접지 않고 상품 아래에 둡니다.
private struct PurchaseTerms: View {
    @Environment(\.manyakTheme) private var theme

    private static let keys: [String.LocalizationValue] = [
        "credit_purchase_terms_refund_window",
        "credit_purchase_terms_no_refund",
        "credit_purchase_terms_minor",
        "credit_purchase_terms_validity",
        "credit_purchase_terms_expired",
        "credit_purchase_terms_order",
        "credit_purchase_terms_withdrawal",
        "credit_purchase_terms_contact",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(String(localized: "credit_purchase_terms_title", bundle: .module))
                .manyakTextStyle(theme.typography.bodyMediumStrong)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                ForEach(Self.keys.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: theme.spacing.inline) {
                        Text(verbatim: "•")
                            .accessibilityHidden(true)
                        Text(String(localized: Self.keys[index], bundle: .module))
                    }
                }
            }
            .manyakTextStyle(theme.typography.bodySmall)
            .foregroundStyle(theme.colors.textSubtle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension PurchaseNotice {
    /// 결제 한 건의 결과 토스트 문구입니다.
    public var message: String {
        switch self {
        case .credited(let totalCredits?):
            String(
                format: String(localized: "credit_purchase_credited", bundle: .module),
                ManyakCreditAmount.formatted(totalCredits)
            )
        case .credited(nil): String(localized: "credit_purchase_credited_unknown_amount", bundle: .module)
        case .pending: String(localized: "credit_purchase_pending", bundle: .module)
        case .rejected: String(localized: "credit_purchase_rejected", bundle: .module)
        case .unconfirmed: String(localized: "credit_purchase_unconfirmed", bundle: .module)
        case .failed: String(localized: "credit_purchase_start_failed", bundle: .module)
        }
    }

    /// 두 문장이거나 다음에 할 일이 담긴 안내는 길게 띄웁니다. 구매 탭에서 이 상태를 알리는 곳이 토스트뿐입니다.
    public var toastLength: ManyakToastLength {
        switch self {
        case .pending, .unconfirmed: .long
        case .credited, .rejected, .failed: .short
        }
    }
}

extension HorizontalAlignment {
    /// 상품 행의 기본 이프 숫자가 시작하는 선입니다.
    fileprivate enum AmountStart: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[.leading]
        }
    }

    fileprivate static let amountStart = HorizontalAlignment(AmountStart.self)
}
