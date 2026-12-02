import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 마이 탭 루트입니다. 프로필, 이프, 페르소나, 이벤트, 알림, 기타, 계정 순서이고 맨 아래에 사업자 정보를 둡니다.
///
/// 하위 화면은 `onNavigate`로 경로만 넘기고 앱 타깃 라우터가 마이 탭 스택에 쌓습니다. 머리글은 셸이 그립니다.
public struct MyScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.manyakToast) private var toast
    @State private var store: MyStore
    /// 확인창이 닫히는 동안 대상이 비어도 제목과 내용을 유지하려고 마지막 대상을 둡니다.
    @State private var shownLinkTarget: AuthProvider?
    private let hasNewNotice: Bool
    private let onNavigate: (Route) -> Void

    /// 화면 값이 다시 만들어질 때마다 Store도 새로 만들어지지만 SwiftUI는 처음 것만 씁니다.
    /// 그래서 Store는 생성자에서 부수효과를 내지 않고 화면이 보일 때 조회를 시작합니다.
    ///
    /// - Parameter hasNewNotice: 공지사항 메뉴의 "새 공지" 배지입니다. 공지 읽음 상태를 가진 앱 타깃이 내립니다.
    public init(store: MyStore, hasNewNotice: Bool, onNavigate: @escaping (Route) -> Void) {
        _store = State(wrappedValue: store)
        self.hasNewNotice = hasNewNotice
        self.onNavigate = onNavigate
    }

    public var body: some View {
        MyContent(
            state: store.state,
            hasNewNotice: hasNewNotice,
            onNavigate: onNavigate,
            onRetryProfile: { store.send(.retryProfile) },
            onCharge: {
                store.send(.chargeTapped)
                onNavigate(.creditCharge(initialTab: .freeCharge))
            },
            onLogout: { store.send(.logout) },
            onSelectTheme: { store.send(.selectTheme($0)) },
            onLink: { store.send(.requestLink($0)) }
        )
        .manyakConfirmationAlert(
            shownLinkTarget.map(MyText.linkConfirmTitle) ?? "",
            isPresented: Binding(
                get: { store.state.linkTarget != nil && !store.state.isLinking },
                set: { if !$0 { store.send(.dismissLink) } }
            ),
            message: linkConfirmMessage,
            confirmLabel: MyText.linkConfirmAction,
            onConfirm: { store.state.linkTarget.map { store.send(.confirmLink($0)) } }
        )
        .onChange(of: store.state.linkTarget) { _, target in
            if let target { shownLinkTarget = target }
        }
        .alert(
            MyText.linkOtherUserTitle,
            isPresented: Binding(
                get: { store.state.showsLinkedToOtherUser },
                set: { if !$0 { store.send(.dismissLinkedToOtherUser) } }
            )
        ) {
            Button(MyText.confirm, role: .cancel) {}
        } message: {
            Text(MyText.linkOtherUserMessage)
        }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .linked(let target): toast?.show(MyText.linkSucceeded(target), length: .short)
                case .alreadyLinked: toast?.show(MyText.linkAlreadyLinked, length: .short)
                case .linkFailed: toast?.show(MyText.linkFailed, length: .short)
                }
            }
        }
        .onAppear { store.send(.appeared) }
        .onDisappear { store.send(.disappeared) }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: store.send(.enteredBackground)
            case .active: store.send(.becameActive)
            default: break
            }
        }
    }

    private var linkConfirmMessage: String? {
        guard let target = shownLinkTarget, let current = store.state.profile?.linkedProviders.first else {
            return nil
        }
        return MyText.linkConfirmMessage(current: current, target: target)
    }
}

/// 상태만으로 그리는 마이 본문입니다.
///
/// 시스템 목록(`List`)의 묶음 모양입니다. 프로필 머리와 사업자 정보 푸터는 목록 바탕 위에 그대로 두고,
/// 이프 카드와 메뉴는 묶음 행입니다.
struct MyContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: MyState
    let hasNewNotice: Bool
    let onNavigate: (Route) -> Void
    let onRetryProfile: () -> Void
    let onCharge: () -> Void
    let onLogout: () -> Void
    var onSelectTheme: (ThemeMode) -> Void = { _ in }
    var onLink: (AuthProvider) -> Void = { _ in }

    private var themeIcon: ManyakIcon {
        switch state.themeMode {
        case .system: .display
        case .light: .sun
        case .dark: .moon
        }
    }

    var body: some View {
        List {
            Group {
                Section {
                    MyProfileHeader(
                        model: state.header,
                        onEdit: { onNavigate(.profileEdit) },
                        onRetry: onRetryProfile,
                        onLink: onLink
                    )
                    .myBareListRow(theme)
                }
                // 프로필 머리와 이프 묶음은 한 덩어리로 보이게 사이를 좁힙니다.
                .listSectionSpacing(.compact)
                Section {
                    MyCreditCard(balance: state.profile?.creditBalance, onCharge: onCharge)
                        .listRowBackground(theme.colors.surfaceRaised)
                }
                MySection(MyText.sectionPersona) {
                    MyMenuRow(MyText.personaManage, icon: .personalCard) { onNavigate(.personaList) }
                }
                MySection(MyText.sectionEvent) {
                    MyInviteMenuRow(inviteReward: state.inputs.inviteReward, layout: .listRow) { onNavigate(.invite) }
                }
                MySection(MyText.sectionDisplay) {
                    themeRow
                }
                MySection(MyText.sectionNotification) {
                    MyMenuRow(MyText.notificationSettings, icon: .bell) { onNavigate(.notificationSettings) }
                    MyMenuRow(
                        MyText.notices,
                        icon: .megaphone,
                        badge: hasNewNotice ? MyText.noticeNewBadge : nil
                    ) { onNavigate(.noticeList) }
                }
                MySection(MyText.sectionEtc) {
                    MyMenuRow(MyText.feedback, icon: .mailbox) { onNavigate(.feedback) }
                    MyMenuRow(MyText.openSourceLicense, icon: .bookOpen) { onNavigate(.openSourceLicenses) }
                    MyMenuRow(
                        MyText.appVersion,
                        icon: .programming,
                        trailingText: state.appVersion ?? MyText.appVersionUnknown
                    )
                }
                MySection(MyText.sectionAccount) {
                    MyMenuRow(
                        MyText.logout,
                        icon: .logout,
                        trailing: .none,
                        isInProgress: state.isLoggingOut,
                        action: onLogout
                    )
                    MyMenuRow(MyText.withdrawal, icon: .userX, tone: .danger) { onNavigate(.withdrawal) }
                }
                // 푸터는 위쪽 구분선과 여백을 직접 가지므로 목록의 섹션 간격은 좁힙니다.
                .listSectionSpacing(.compact)
                Section {
                    ManyakBusinessInfoFooter(
                        onOpenTerms: { onNavigate(.legal(.terms)) },
                        onOpenPrivacy: { onNavigate(.legal(.privacy)) }
                    )
                    .myBareListRow(theme)
                }
            }
            // 로그아웃은 되돌리지 않으므로 정리가 끝나 루트가 바뀔 때까지 다른 이동도 받지 않습니다. 스크롤은 둡니다.
            .disabled(state.isLoggingOut)
        }
        .listStyle(.insetGrouped)
        // 프로필 머리가 제목 바로 아래 오도록 첫 섹션 위의 기본 여백을 없앱니다. 머리는 자기 여백을 가집니다.
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(theme.colors.surface)
    }

    /// 행을 누르면 세 값이 담긴 시스템 메뉴가 열리고 지금 값에 체크가 붙습니다.
    private var themeRow: some View {
        Menu {
            Picker(MyText.theme, selection: Binding(get: { state.themeMode }, set: onSelectTheme)) {
                ForEach(ThemeMode.allCases, id: \.self) { mode in
                    Text(MyText.themeMode(mode)).tag(mode)
                }
            }
        } label: {
            MyMenuRow(
                MyText.theme,
                icon: themeIcon,
                trailingText: MyText.themeMode(state.themeMode),
                trailing: .menu
            )
        }
    }
}

extension View {
    /// 묶음 바탕 없이 목록 바탕 위에 그대로 놓는 행입니다. 안쪽 여백은 내용이 직접 둡니다.
    fileprivate func myBareListRow(_ theme: ManyakTheme) -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(theme.colors.surface)
            .listRowSeparator(.hidden)
    }
}

/// 섹션 제목과 메뉴 행 묶음입니다. 제목은 시스템 목록의 섹션 머리글입니다.
struct MySection<Rows: View>: View {
    @Environment(\.manyakTheme) private var theme

    private let title: String
    private let rows: Rows

    init(_ title: String, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.rows = rows()
    }

    var body: some View {
        Section {
            rows
                .listRowBackground(theme.colors.surfaceRaised)
        } header: {
            Text(title)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .textCase(nil)
        }
    }
}

/// 마이 메뉴 행입니다. 왼쪽 20pt 아이콘, 12pt 뒤 라벨, 오른쪽 16pt 꺾쇠입니다.
///
/// `action`이 없으면 버전 정보처럼 값만 보이는 행입니다. 처리 중이면 꺾쇠 자리에 스피너를 두고 누를 수 없습니다.
/// 목록 행(`listRow`)은 여백, 높이와 눌림을 시스템 목록이 주고, 목록 밖(`standalone`)에서는 행이 직접 둡니다.
struct MyMenuRow: View {
    enum Tone {
        case standard
        case danger
    }

    enum Trailing {
        /// 다른 화면으로 가는 꺾쇠입니다. 누를 수 있는 행에만 보입니다.
        case chevron
        /// 시스템 메뉴가 열리는 행의 위아래 꺾쇠입니다.
        case menu
        case none
    }

    enum Layout {
        case standalone
        case listRow
    }

    @Environment(\.manyakTheme) private var theme

    private let label: String
    private let icon: ManyakIcon
    private let subtitle: MyMenuSubtitle?
    private let badge: String?
    private let trailingText: String?
    private let trailing: Trailing
    private let tone: Tone
    private let isInProgress: Bool
    private let layout: Layout
    private let action: (() -> Void)?

    init(
        _ label: String,
        icon: ManyakIcon,
        subtitle: MyMenuSubtitle? = nil,
        badge: String? = nil,
        trailingText: String? = nil,
        trailing: Trailing = .chevron,
        tone: Tone = .standard,
        isInProgress: Bool = false,
        layout: Layout = .listRow,
        action: (() -> Void)? = nil
    ) {
        self.label = label
        self.icon = icon
        self.subtitle = subtitle
        self.badge = badge
        self.trailingText = trailingText
        self.trailing = trailing == .chevron && action == nil ? .none : trailing
        self.tone = tone
        self.isInProgress = isInProgress
        self.layout = layout
        self.action = action
    }

    var body: some View {
        if let action {
            button(action)
                .disabled(isInProgress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityName)
                .accessibilityValue(trailingText ?? "")
                .accessibilityAddTraits(.isButton)
        } else {
            laidOut
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityName)
                .accessibilityValue(trailingText ?? "")
        }
    }

    @ViewBuilder
    private func button(_ action: @escaping () -> Void) -> some View {
        switch layout {
        case .standalone:
            Button(action: action) { laidOut }
                .buttonStyle(.manyakPressable(Rectangle()))
        case .listRow:
            // 기본 스타일이라 시스템 목록이 행 전체의 눌림을 줍니다.
            Button(action: action) { laidOut }
        }
    }

    @ViewBuilder
    private var laidOut: some View {
        switch layout {
        case .standalone:
            content
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.compact)
                .frame(maxWidth: .infinity, minHeight: theme.sizes.control, alignment: .leading)
                .contentShape(Rectangle())
        case .listRow:
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
    }

    private var accessibilityName: String {
        [label, badge, subtitle?.accessibilityText].compactMap(\.self).joined(separator: ", ")
    }

    private var contentColor: Color {
        switch tone {
        case .standard: theme.colors.text
        case .danger: theme.colors.textDanger
        }
    }

    private var content: some View {
        HStack(spacing: theme.spacing.component) {
            Image(icon)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                .foregroundStyle(contentColor)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: theme.spacing.compact) {
                    Text(label)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(contentColor)
                    if let badge {
                        Text(badge)
                            .manyakTextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.textDanger)
                            .padding(.horizontal, theme.spacing.compact)
                            .padding(.vertical, theme.spacing.hairline)
                            .background(theme.colors.backgroundDangerSubtle, in: theme.shapes.pill)
                    }
                }
                if let subtitle {
                    subtitle
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // 구분선이 아이콘 아래가 아니라 라벨 시작에서 시작하게 합니다.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if let trailingText {
                Text(trailingText)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            if isInProgress {
                ManyakProgressView(controlSize: .small)
            } else {
                trailingIcon
            }
        }
    }

    @ViewBuilder
    private var trailingIcon: some View {
        switch trailing {
        case .chevron:
            Image(ManyakIcon.chevronRight)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtlest)
        case .menu:
            Image(systemName: "chevron.up.chevron.down")
                .resizable()
                .scaledToFit()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtlest)
        case .none:
            EmptyView()
        }
    }
}

/// 라벨 아래 강조색 보조 문구입니다. 라벨과 한 문장으로 이어 읽힙니다.
/// 아직 받지 못한 수치가 있으면 자리표시에 맥박을 주고 VoiceOver는 문구를 읽지 않습니다.
struct MyMenuSubtitle: View {
    @Environment(\.manyakTheme) private var theme

    let text: String
    let isPending: Bool

    var accessibilityText: String? {
        isPending ? nil : text
    }

    var body: some View {
        Text(text)
            .manyakTextStyle(theme.typography.labelSmall)
            .foregroundStyle(theme.colors.textBrand)
            .modifier(PendingPulse(isPending: isPending))
    }
}

private struct PendingPulse: ViewModifier {
    let isPending: Bool

    func body(content: Content) -> some View {
        if isPending {
            content.manyakSkeletonPulse()
        } else {
            content
        }
    }
}

/// 친구 초대로 가는 행입니다. 마이와 이프 충전의 무료 충전 탭이 같은 행을 쓰고, 충전 화면에는 앱 조립 객체가 넘깁니다.
public struct MyInviteMenuRow: View {
    private let inviteReward: Int?
    private let action: () -> Void

    private let layout: MyMenuRow.Layout

    /// 목록 밖에 두는 행입니다. 여백과 눌림을 행이 직접 둡니다.
    ///
    /// - Parameter inviteReward: 서버 정책의 초대 보상입니다. 받지 못했으면 `nil`이고 수치 자리에 자리표시를 둡니다.
    public init(inviteReward: Int?, action: @escaping () -> Void) {
        self.init(inviteReward: inviteReward, layout: .standalone, action: action)
    }

    init(inviteReward: Int?, layout: MyMenuRow.Layout, action: @escaping () -> Void) {
        self.inviteReward = inviteReward
        self.layout = layout
        self.action = action
    }

    public var body: some View {
        MyMenuRow(
            MyText.invite,
            icon: .people,
            subtitle: MyMenuSubtitle(
                text: MyText.inviteReward(inviteReward.map(CreditText.amount) ?? MyText.amountPlaceholder),
                isPending: inviteReward == nil
            ),
            layout: layout,
            action: action
        )
    }
}

/// 마이 이프 묶음 행입니다. 왼쪽 위 "내 이프", 그 아래 잔액이고 오른쪽에 강조색 "충전"을 둡니다.
///
/// 잔액을 모르면 라벨만 남기고 0이나 임의 수치를 보이지 않습니다. 글자가 커져 한 줄에 들어가지 않으면
/// 숫자가 중간에서 끊기지 않도록 "충전"을 잔액 아래로 내립니다.
struct MyCreditCard: View {
    @Environment(\.manyakTheme) private var theme

    let balance: Int?
    let onCharge: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: theme.spacing.compact) {
                summary
                    .frame(maxWidth: .infinity, alignment: .leading)
                chargeButton
            }
            VStack(alignment: .leading, spacing: theme.spacing.component) {
                summary
                chargeButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 목록 행 안쪽 여백보다 조금 더 두어 잔액과 버튼이 묶음 가장자리에 붙지 않게 합니다.
        .padding(.vertical, theme.spacing.compact)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: theme.spacing.inline) {
            Text(MyText.creditBalanceLabel)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            if let balance {
                ManyakCreditAmount(balance, style: \.titleMediumStrong)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var chargeButton: some View {
        ManyakButton(MyText.creditCharge, controlSize: .regular, action: onCharge)
    }
}
