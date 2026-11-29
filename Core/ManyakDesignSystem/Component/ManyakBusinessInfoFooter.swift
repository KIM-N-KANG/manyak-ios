import SwiftUI

/// 홈과 마이 맨 아래에 항상 펼쳐 두는 사업자 정보와 약관 링크입니다.
///
/// 위 내용과의 간격 48pt는 푸터가 가지므로 쓰는 화면은 간격을 더하지 않고 바로 붙입니다.
/// 내용이 화면보다 짧아도 화면 맨 아래로 밀지 않습니다. 사업자정보 확인은 푸터가 앱 밖 브라우저로 열고
/// 두 문서 링크는 콜백으로 넘겨 앱 타깃 라우터가 진입한 탭 스택에 문서 화면을 쌓습니다.
public struct ManyakBusinessInfoFooter: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @Environment(\.manyakToast) private var toast

    private let onOpenTerms: () -> Void
    private let onOpenPrivacy: () -> Void

    public init(onOpenTerms: @escaping () -> Void, onOpenPrivacy: @escaping () -> Void) {
        self.onOpenTerms = onOpenTerms
        self.onOpenPrivacy = onOpenPrivacy
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(theme.colors.border)
                .frame(height: theme.sizes.borderWidth)
                .padding(.top, Self.topGap)
            BusinessInfoPairs()
                .padding(.top, theme.spacing.gutter)
            BusinessInfoLinks(
                onOpenTerms: onOpenTerms,
                onOpenPrivacy: onOpenPrivacy,
                onOpenBusinessInfo: openBusinessInfo
            )
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, bottomPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 링크 줄은 터치 영역 44pt를 높이로 가져 글자 위아래에 여백을 품습니다. 맨 아래 보이는 여백이 16pt가 되도록
    /// 품은 여백만큼 덜 둡니다. 글자가 커져 줄이 44pt를 넘으면 품은 여백이 없어 16pt를 그대로 둡니다.
    private var bottomPadding: CGFloat {
        let lineHeight = theme.typography.bodySmall.metrics(for: dynamicTypeSize).lineHeight
        let inherent = max(0, (theme.sizes.minimumTouchTarget - lineHeight) / 2)
        return max(0, theme.spacing.gutter - inherent)
    }

    /// 위 내용의 끝에서 구분선까지입니다. 토큰 두 개를 더한 값이 아니라 푸터 배치가 정한 거리입니다.
    private static let topGap: CGFloat = 48

    private func openBusinessInfo() {
        guard let url = BusinessInfo.ftcURL else {
            showOpenFailed()
            return
        }
        openURL(url) { accepted in
            if !accepted {
                showOpenFailed()
            }
        }
    }

    private func showOpenFailed() {
        toast?.show(String(localized: "business_info_open_failed", bundle: .module), length: .short)
    }
}

/// 표시 순서대로의 사업자 정보입니다. 값은 항목마다 String Catalog에 따로 두어 한 값만 바꿀 수 있습니다.
enum BusinessInfo {
    struct Pair: Identifiable {
        let label: String
        let value: String

        var id: String { label }
    }

    static var pairs: [Pair] {
        [
            Pair(
                label: String(localized: "business_info_company_label", bundle: .module),
                value: String(localized: "business_info_company", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_representative_label", bundle: .module),
                value: String(localized: "business_info_representative", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_registration_number_label", bundle: .module),
                value: registrationNumber
            ),
            Pair(
                label: String(localized: "business_info_mail_order_number_label", bundle: .module),
                value: String(localized: "business_info_mail_order_number", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_address_label", bundle: .module),
                value: String(localized: "business_info_address", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_phone_label", bundle: .module),
                value: String(localized: "business_info_phone", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_email_label", bundle: .module),
                value: String(localized: "business_info_email", bundle: .module)
            ),
            Pair(
                label: String(localized: "business_info_hosting_label", bundle: .module),
                value: String(localized: "business_info_hosting", bundle: .module)
            ),
        ]
    }

    static var registrationNumber: String {
        String(localized: "business_info_registration_number", bundle: .module)
    }

    /// 공정거래위원회 사업자정보 공개 페이지입니다. 표시하는 사업자등록번호의 숫자만 넘겨 두 값이 갈라지지 않게 합니다.
    static var ftcURL: URL? {
        let digits = registrationNumber.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }
        var components = URLComponents(string: "https://www.ftc.go.kr/bizCommPop.do")
        components?.queryItems = [URLQueryItem(name: "wrkr_no", value: digits)]
        return components?.url
    }
}

/// 라벨과 값의 쌍을 쌍 단위로 줄 바꿈합니다. VoiceOver는 쌍마다 라벨과 값을 한 번에 읽습니다.
private struct BusinessInfoPairs: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        FooterFlowLayout(horizontalSpacing: theme.spacing.component, verticalSpacing: theme.spacing.inline) {
            ForEach(BusinessInfo.pairs) { pair in
                HStack(alignment: .firstTextBaseline, spacing: theme.spacing.inline) {
                    Text(pair.label)
                    Text(pair.value)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .manyakTextStyle(theme.typography.bodySmall)
        .foregroundStyle(theme.colors.textSubtle)
    }
}

/// "서비스 이용약관", "개인정보 처리방침", "사업자정보 확인"과 세로선입니다. 좁으면 다음 줄로 넘기고
/// 세로선은 같은 줄의 링크 사이에만 둡니다. 묶음 하나로 두고 이름은 "약관 및 정책"입니다.
private struct BusinessInfoLinks: View {
    @Environment(\.manyakTheme) private var theme

    let onOpenTerms: () -> Void
    let onOpenPrivacy: () -> Void
    let onOpenBusinessInfo: () -> Void

    var body: some View {
        // 줄마다 44pt 높이를 가지므로 넘긴 줄 사이에 간격을 더하지 않습니다. 터치 영역이 서로 겹치지 않습니다.
        FooterFlowLayout(horizontalSpacing: theme.spacing.compact, verticalSpacing: 0, separatorsBetweenItems: true) {
            link("business_info_terms", action: onOpenTerms)
            separator
            link("business_info_privacy", action: onOpenPrivacy)
            separator
            link("business_info_ftc", action: onOpenBusinessInfo)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "business_info_links", bundle: .module))
    }

    private var separator: some View {
        Rectangle()
            .fill(theme.colors.border)
            .accessibilityHidden(true)
    }

    private func link(_ key: String.LocalizationValue, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(String(localized: key, bundle: .module))
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
                .frame(minHeight: theme.sizes.minimumTouchTarget)
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.menuItem))
    }
}

/// 자식을 왼쪽부터 늘어놓고 남은 폭에 들어가지 않으면 다음 줄로 넘깁니다. 줄보다 넓은 자식은 줄 폭 안에서 접습니다.
///
/// `separatorsBetweenItems`이면 홀수 번째 자식을 앞뒤 항목 사이의 세로선으로 보고, 같은 줄의 두 항목 사이에서만
/// 1pt 폭과 12pt 높이로 그립니다. 줄 끝에 걸린 세로선은 크기 없이 둡니다.
struct FooterFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    var separatorsBetweenItems = false

    static let separatorSize = CGSize(width: 1, height: 12)

    struct Placement: Equatable {
        var frame: CGRect
        var isHidden: Bool
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let placements = arrange(subviews.map { subview in { subview.sizeThatFits($0) } }, width: proposal.width)
        let used = placements.filter { !$0.isHidden }
        let height = used.map(\.frame.maxY).max() ?? 0
        let usedWidth = used.map(\.frame.maxX).max() ?? 0
        return CGSize(width: proposal.width ?? usedWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placements = arrange(subviews.map { subview in { subview.sizeThatFits($0) } }, width: bounds.width)
        for (index, placement) in placements.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + placement.frame.minX, y: bounds.minY + placement.frame.minY),
                proposal: ProposedViewSize(placement.isHidden ? .zero : placement.frame.size)
            )
        }
    }

    /// 자식마다 제안 크기에 대한 크기를 받아 자리를 정합니다. 폭을 모르면 한 줄로 늘어놓습니다.
    func arrange(_ measures: [(ProposedViewSize) -> CGSize], width: CGFloat?) -> [Placement] {
        let width = width ?? .infinity
        var placements = Array(repeating: Placement(frame: .zero, isHidden: true), count: measures.count)
        var line: [Int] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var pendingSeparator: Int?

        func finishLine() {
            // 같은 줄의 항목과 세로선은 줄의 세로 가운데에 둡니다.
            for index in line {
                placements[index].frame.origin.y = y + (lineHeight - placements[index].frame.height) / 2
            }
            y += lineHeight + verticalSpacing
            line = []
            x = 0
            lineHeight = 0
        }

        for (index, measure) in measures.enumerated() {
            if separatorsBetweenItems, !index.isMultiple(of: 2) {
                pendingSeparator = index
                continue
            }
            let ideal = measure(.unspecified)
            let separatorWidth = pendingSeparator == nil ? 0 : Self.separatorSize.width + horizontalSpacing
            if !line.isEmpty, x + horizontalSpacing + separatorWidth + ideal.width > width {
                finishLine()
            }
            if let separator = pendingSeparator, !line.isEmpty {
                x += horizontalSpacing
                placements[separator] = Placement(
                    frame: CGRect(origin: CGPoint(x: x, y: 0), size: Self.separatorSize),
                    isHidden: false
                )
                line.append(separator)
                x += Self.separatorSize.width
                lineHeight = max(lineHeight, Self.separatorSize.height)
            }
            pendingSeparator = nil
            if !line.isEmpty {
                x += horizontalSpacing
            }
            let remaining = max(width - x, 0)
            let size = ideal.width > remaining ? measure(ProposedViewSize(width: remaining, height: nil)) : ideal
            placements[index] = Placement(frame: CGRect(origin: CGPoint(x: x, y: 0), size: size), isHidden: false)
            line.append(index)
            x += size.width
            lineHeight = max(lineHeight, size.height)
        }
        if !line.isEmpty {
            finishLine()
        }
        return placements
    }
}
