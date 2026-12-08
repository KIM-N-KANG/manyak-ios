import SwiftUI

/// 이프 마크를 앞세운 이프 수치입니다. 숫자는 고정폭이고 마크는 옆 글자 크기를 따릅니다.
///
/// 마크는 장식이라 VoiceOver가 읽지 않고 숫자만 읽습니다. 값을 모르면 숫자 자리에만 자리표시를 두고
/// 골격과 같은 맥박을 얹습니다. 자리표시는 실제 값이 아니라 VoiceOver가 읽지 않습니다.
public struct ManyakCreditAmount: View {
    @Environment(\.manyakTheme) private var theme

    private let amount: Int?
    private let style: KeyPath<ManyakTypography, ManyakTextStyle>
    private let color: KeyPath<ManyakColors, Color>

    /// - Parameter amount: 받지 못했으면 `nil`입니다. 0으로 바꿔 넘기지 않습니다.
    public init(
        _ amount: Int?,
        style: KeyPath<ManyakTypography, ManyakTextStyle> = \.bodyMedium,
        color: KeyPath<ManyakColors, Color> = \.text
    ) {
        self.amount = amount
        self.style = style
        self.color = color
    }

    public var body: some View {
        let textStyle = theme.typography[keyPath: style]
        HStack(spacing: theme.spacing.inline) {
            ManyakCreditMark(sizedLike: textStyle)
            if let amount {
                Text(Self.formatted(amount))
                    .monospacedDigit()
            } else {
                Text(verbatim: Self.placeholder)
                    .monospacedDigit()
                    .manyakSkeletonPulse()
                    .accessibilityHidden(true)
            }
        }
        .manyakTextStyle(textStyle)
        .foregroundStyle(theme.colors[keyPath: color])
    }

    /// 값을 모를 때 숫자 자리를 채우는 표시입니다. 대체 수치가 아닙니다.
    static let placeholder = "000"

    /// 문구가 한국어 하나뿐이라 기기 지역 설정과 관계없이 한국어 규칙으로 천 단위를 끊습니다.
    public static func formatted(_ amount: Int) -> String {
        amount.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR")))
    }
}

/// 이프 수치 앞에 두는 이프 마크입니다. 정사각형이고 곁 글자와 같은 비율로 글자 크기 설정을 따릅니다.
///
/// 원본 색 그대로 그리고, 장식이라 VoiceOver가 읽지 않습니다. 수치와의 간격은 쓰는 쪽이 둡니다.
public struct ManyakCreditMark: View {
    private let side: CGFloat
    private let style: ManyakTextStyle

    /// 곁 수치의 글자 크기와 같은 한 변으로 수치 바로 앞에 붙여 씁니다.
    /// - Parameter style: 마크 옆 수치의 글자 스타일입니다.
    public init(sizedLike style: ManyakTextStyle) {
        self.init(side: style.size, scaledLike: style)
    }

    /// 여러 줄 묶음 앞의 행 아이콘처럼 글자 크기와 다른 한 변으로 씁니다.
    /// - Parameters:
    ///   - side: 기본 글자 크기에서의 한 변입니다.
    ///   - style: 마크 옆 주 글자의 글자 스타일입니다.
    public init(side: CGFloat, scaledLike style: ManyakTextStyle) {
        self.side = side
        self.style = style
    }

    public var body: some View {
        Image(ManyakIcon.ifCreditMark)
            .resizable()
            .manyakIconFrame(side, scaledLike: style)
            .accessibilityHidden(true)
    }
}

/// 회원 잔액 상자입니다. 중립 배경 위에 "내 이프"를 두고 그 아래 오른쪽에 큰 수치를 둡니다.
///
/// VoiceOver는 "내 이프"와 수치를 한 요소로 읽습니다. 잔액을 모르면 수치 자리에만 자리표시를 둡니다.
public struct ManyakCreditBalanceCard: View {
    @Environment(\.manyakTheme) private var theme

    private let balance: Int?

    /// - Parameter balance: 받지 못했으면 `nil`입니다. 0으로 바꿔 넘기지 않습니다.
    public init(balance: Int?) {
        self.balance = balance
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(String(localized: "credit_balance_label", bundle: .module))
                .manyakTextStyle(theme.typography.bodyMediumStrong)
                .foregroundStyle(theme.colors.textSubtle)
            ManyakCreditAmount(balance, style: \.headlineSmall)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(theme.spacing.gutter)
        .background(theme.colors.surfaceGroupedRow, in: theme.shapes.groupedRow)
        .accessibilityElement(children: .combine)
    }
}

/// 회색 상자 안의 "내 이프" 잔액과 오른쪽 캡슐 버튼(`ManyakInsetButton`)입니다. 마이 탭과 채팅 메뉴가 같은 모양으로 씁니다.
///
/// 접근성 글자 크기에서는 숫자가 낱글자로 꺾이지 않게 버튼을 잔액 아래 줄로 내립니다. 잔액을 모르면 수치 자리에만
/// 자리표시를 둡니다. 바탕과 모서리는 놓이는 자리(묶음 목록 행, 시트 위 상자)가 정합니다.
public struct ManyakCreditSummary<Actions: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let balance: Int?
    private let actions: Actions

    /// - Parameter balance: 받지 못했으면 `nil`입니다. 0으로 바꿔 넘기지 않습니다.
    public init(balance: Int?, @ViewBuilder actions: () -> Actions) {
        self.balance = balance
        self.actions = actions()
    }

    public var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.component))
            : AnyLayout(HStackLayout(spacing: theme.spacing.component))
        layout {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(String(localized: "credit_balance_label", bundle: .module))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                ManyakCreditAmount(balance, style: \.titleMediumStrong)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: theme.spacing.compact) { actions }
        }
        .padding(theme.spacing.gutter)
    }
}

/// 이프 부족 시트가 그릴 값입니다. 소비 화면이 자기 Store의 부족 상태에서 만듭니다.
public struct ManyakCreditShortageSheetModel: Equatable, Sendable {
    public var isPresented: Bool
    /// 오늘 출석하지 않은 것을 알 때만 `true`입니다. 출석 여부를 모르면 `false`입니다.
    public var showsAttendance: Bool
    /// 출석 요청 중이면 출석 버튼 문구를 "출석 체크 중"으로 바꿉니다.
    public var isClaimingAttendance: Bool
    /// 충전으로 떠날 준비 중이면 "이프 충전하기" 문구 자리에 스피너를 둡니다.
    public var isCharging: Bool

    public init(isPresented: Bool, showsAttendance: Bool, isClaimingAttendance: Bool, isCharging: Bool) {
        self.isPresented = isPresented
        self.showsAttendance = showsAttendance
        self.isClaimingAttendance = isClaimingAttendance
        self.isCharging = isCharging
    }

    /// 처리 중에는 세 버튼, 끌어내리기와 바깥 탭을 잠급니다.
    var isBusy: Bool {
        isClaimingAttendance || isCharging
    }
}

extension View {
    /// 열려 있으면 이 화면 위에 이프 부족 시트를 띄웁니다. 끌어내리기와 바깥 탭은 `onClose`로 보냅니다.
    public func manyakCreditShortageSheet(
        _ model: ManyakCreditShortageSheetModel,
        onCharge: @escaping () -> Void,
        onClaimAttendance: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) -> some View {
        modifier(
            CreditShortageSheetPresenter(
                model: model,
                onCharge: onCharge,
                onClaimAttendance: onClaimAttendance,
                onClose: onClose
            )
        )
    }
}

private struct CreditShortageSheetPresenter: ViewModifier {
    let model: ManyakCreditShortageSheetModel
    let onCharge: () -> Void
    let onClaimAttendance: () -> Void
    let onClose: () -> Void

    // 상태는 Store를 거쳐 늦게 바뀌므로 시스템 시트에는 바로 바뀌는 값을 줍니다.
    // 상태를 그대로 주면 끌어내린 직후 아직 열린 상태를 읽고 시트를 다시 띄울 수 있습니다.
    @State private var isShown = false
    // 닫히는 동안에도 마지막 내용을 그려 출석 버튼이 닫히는 시트에서 갑자기 사라지지 않게 합니다.
    @State private var shownModel: ManyakCreditShortageSheetModel?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isShown) {
                CreditShortageSheet(
                    model: model.isPresented ? model : (shownModel ?? model),
                    onCharge: onCharge,
                    onClaimAttendance: onClaimAttendance,
                    onClose: onClose
                )
            }
            .onChange(of: model.isPresented, initial: true) { _, presented in
                isShown = presented
            }
            .onChange(of: model, initial: true) { _, model in
                if model.isPresented {
                    shownModel = model
                }
                // 잠금이 반영되기 직전에 끌어내리면 상태는 닫기를 무시해 처리 중인 채로 남으므로 시트를 다시 띄웁니다.
                // 처리 중이 아닐 때 늦게 온 변경으로는 다시 띄우지 않습니다. 끌어내린 뒤의 닫기가 곧 반영됩니다.
                if model.isPresented, model.isBusy {
                    isShown = true
                }
            }
            .onChange(of: isShown) { _, isShown in
                if !isShown, model.isPresented {
                    onClose()
                }
            }
    }
}

/// 이프 부족 시트의 내용입니다. 위쪽 막대에 제목과 닫기를 두고 본문은 설명, "이프 충전하기",
/// 오늘 미출석일 때 "출석 체크하기" 순서입니다.
private struct CreditShortageSheet: View {
    @Environment(\.manyakTheme) private var theme

    let model: ManyakCreditShortageSheetModel
    let onCharge: () -> Void
    let onClaimAttendance: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            Text(String(localized: "credit_shortage_description", bundle: .module))
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .manyakSheetContent(
            title: String(localized: "credit_shortage_title", bundle: .module),
            isLocked: model.isBusy,
            onClose: onClose,
            actionsSpacing: theme.spacing.block
        ) {
            VStack(spacing: theme.spacing.compact) {
                ManyakButton(
                    String(localized: "credit_shortage_charge", bundle: .module),
                    isInProgress: model.isCharging,
                    fillsWidth: true,
                    action: onCharge
                )
                .disabled(model.isClaimingAttendance)
                if model.showsAttendance {
                    ManyakButton(
                        model.isClaimingAttendance
                            ? String(localized: "credit_shortage_attendance_in_progress", bundle: .module)
                            : String(localized: "credit_shortage_attendance", bundle: .module),
                        role: .neutral,
                        fillsWidth: true,
                        action: onClaimAttendance
                    )
                    .disabled(model.isBusy)
                }
            }
        }
    }
}
