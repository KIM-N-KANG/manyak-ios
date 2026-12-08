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
            // 골격도 상품과 같은 행 상자에 둬 상품을 받은 뒤 상자 높이가 바뀌지 않습니다.
            ForEach(0..<OfferSkeleton.rowCount, id: \.self) { index in
                OfferSkeleton()
                    .offerListRow(isFirst: index == 0, isLast: index == OfferSkeleton.rowCount - 1)
            }
        case .failed:
            ManyakLoadFailedView(
                message: String(localized: "credit_purchase_load_failed", bundle: .module),
                onRetry: onRetry
            )
            .manyakStateRow(height: stateHeight)
        case .loaded(let offers):
            if case .crediting = progress {
                CreditingStatus()
                    .padding(.horizontal, theme.spacing.groupedRowInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.top, theme.spacing.gutter)
                    .manyakPlainRow()
            }
            let prices = offers.map(\.displayPrice)
            ForEach(Array(offers.enumerated()), id: \.element.id) { index, offer in
                OfferRow(offer: offer, prices: prices, progress: progress) { onPurchase(offer.id) }
                    .offerListRow(isFirst: index == 0, isLast: index == offers.count - 1)
            }
            PurchaseTerms()
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.gutter)
                .padding(.bottom, theme.spacing.screenBottom)
                .manyakPlainRow()
        }
    }
}

extension View {
    /// 상품 행을 마이 메뉴(시스템 묶음 목록)의 행처럼 놓습니다. 행 위아래 여백과 구분선은 시스템 목록이 주고, 좌우는
    /// 묶음 행 상자와 같은 자리입니다. 바탕을 행마다 그려 이어 붙이면 모서리가 둥근 상자 하나로 보입니다.
    /// 첫 행은 위 세그먼트와 `gutter`만큼 띄웁니다.
    fileprivate func offerListRow(isFirst: Bool, isLast: Bool) -> some View {
        modifier(OfferListRow(isFirst: isFirst, isLast: isLast))
    }
}

private struct OfferListRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let isFirst: Bool
    let isLast: Bool

    func body(content: Content) -> some View {
        let radius = theme.shapes.groupedRow.cornerSize.width
        let top = isFirst ? theme.spacing.gutter : 0
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            // 구분선이 행 상자 오른쪽 안쪽 여백에서 끝나게 합니다. 마이 메뉴의 구분선과 같은 자리입니다.
            .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
            .padding(.top, top)
            .listRowInsets(.horizontal, theme.spacing.gutter + theme.spacing.groupedRowInset)
            .listRowSeparator(isFirst ? .hidden : .visible, edges: .top)
            .listRowSeparator(isLast ? .hidden : .visible, edges: .bottom)
            .listRowBackground(
                UnevenRoundedRectangle(
                    topLeadingRadius: isFirst ? radius : 0,
                    bottomLeadingRadius: isLast ? radius : 0,
                    bottomTrailingRadius: isLast ? radius : 0,
                    topTrailingRadius: isFirst ? radius : 0
                )
                .fill(theme.colors.surfaceGroupedRow)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, top)
            )
    }
}

/// 상품 한 줄입니다. 왼쪽은 이프 마크와 기본 이프, 보너스가 있으면 그 아래 보너스 이프, 오른쪽은 가격 버튼입니다.
/// 접근성 글자 크기에서는 수량과 가격이 한 줄에 들어가지 않아 가격 버튼을 수량 아래에 둡니다.
private struct OfferRow: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let offer: CreditOffer
    /// 화면의 모든 가격입니다. 가격 버튼은 이 중 가장 긴 가격의 너비로 맞춥니다.
    let prices: [String]
    let progress: PurchaseProgress
    let onPurchase: () -> Void

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.gutter))
        layout {
            OfferAmount(product: offer.product, reservesBonusLine: !dynamicTypeSize.isAccessibilitySize)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            PriceButton(
                price: offer.displayPrice,
                prices: prices,
                isInProgress: progress == .paying(productID: offer.id),
                // VoiceOver는 가격 버튼 하나로 수량과 가격을 함께 읽어, 버튼만 탐색해도 무엇을 사는지 알 수 있게 합니다.
                accessibilityLabel: accessibilityLabel,
                action: onPurchase
            )
            .disabled(progress.isBusy)
        }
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

/// 가격 버튼입니다. 가격마다 글자 수가 달라도 모든 버튼이 가장 긴 가격의 버튼 너비로 같게 보입니다.
///
/// 보이지 않는 가격 버튼들이 너비와 높이를 정하고, 보이는 버튼이 그 자리를 채웁니다. 통화와 글자 크기가 바뀌어도
/// 그려진 버튼 기준이라 따로 재지 않습니다.
private struct PriceButton: View {
    let price: String
    let prices: [String]
    let isInProgress: Bool
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        ZStack {
            ForEach(prices.indices, id: \.self) { index in
                ManyakButton(prices[index], controlSize: .regular) {}
                    .hidden()
            }
        }
        .accessibilityHidden(true)
        .overlay {
            ManyakButton(
                price,
                isInProgress: isInProgress,
                fillsWidth: true,
                fillsHeight: true,
                controlSize: .regular,
                action: action
            )
            .accessibilityLabel(accessibilityLabel)
        }
    }
}

private struct OfferAmount: View {
    @Environment(\.manyakTheme) private var theme

    let product: CreditProduct
    /// 보너스가 없는 상품도 보너스가 있는 상품과 행 높이가 같도록 두 줄 자리를 잡고 한 줄을 그 가운데에 둡니다.
    /// 가격 버튼을 아래로 내리는 접근성 글자 크기에서는 빈 줄이 버튼과 수량 사이를 벌리므로 잡지 않습니다.
    let reservesBonusLine: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            if product.bonusCredits == 0 && reservesBonusLine {
                lines(bonus: 0).hidden()
            }
            lines(bonus: product.bonusCredits > 0 ? product.bonusCredits : nil)
        }
    }

    /// `bonus`가 없으면 기본 이프 한 줄입니다.
    private func lines(bonus: Int?) -> some View {
        let style = theme.typography.bodyLargeStrong
        // 마크는 기본 이프 줄의 가운데에 두고, 보너스는 기본 이프 숫자의 시작선에 맞춥니다.
        return VStack(alignment: .amountStart, spacing: theme.spacing.hairline) {
            HStack(spacing: theme.spacing.inline) {
                ManyakCreditMark(sizedLike: style)
                Text(Self.base(product.baseCredits))
                    .monospacedDigit()
                    .manyakTextStyle(style)
                    .foregroundStyle(theme.colors.text)
                    .alignmentGuide(.amountStart) { $0[.leading] }
                    // 구분선이 마크 아래가 아니라 숫자 시작에서 시작하게 합니다.
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            if let bonus {
                Text(Self.bonus(bonus))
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

/// 상품 행 하나 자리의 골격입니다. 상품 행과 같은 배치에 기본 이프와 보너스 두 줄, 가격 버튼 자리를 둬
/// 상품을 받은 뒤 행 높이와 구분선 시작이 바뀌지 않습니다.
private struct OfferSkeleton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    static let rowCount = 6

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.compact))
            : AnyLayout(HStackLayout(spacing: theme.spacing.gutter))
        let amountStyle = theme.typography.bodyLargeStrong
        ManyakSkeleton {
            layout {
                HStack(alignment: .top, spacing: theme.spacing.inline) {
                    ManyakCreditMark(sizedLike: amountStyle).hidden()
                    VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                        Text(verbatim: "0,000 이프")
                            .manyakTextStyle(amountStyle)
                            .manyakSkeletonPlaceholder()
                        Text(verbatim: "+000 이프")
                            .manyakTextStyle(theme.typography.bodyMediumStrong)
                            .manyakSkeletonPlaceholder()
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    ManyakButton("₩00,000", controlSize: .regular) {}.hidden()
                    Text(verbatim: "₩00,000")
                        .manyakTextStyle(theme.typography.labelLarge)
                        .manyakSkeletonPlaceholder()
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
