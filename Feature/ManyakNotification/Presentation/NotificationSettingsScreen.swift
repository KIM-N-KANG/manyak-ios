import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 알림 설정입니다. 기기 알림이 꺼져 있으면 위에 안내와 알림 켜기를 두고 스위치를 잠급니다.
public struct NotificationSettingsScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var store: NotificationSettingsStore
    private let onOpenPrivacy: () -> Void

    public init(store: NotificationSettingsStore, onOpenPrivacy: @escaping () -> Void) {
        _store = State(wrappedValue: store)
        self.onOpenPrivacy = onOpenPrivacy
    }

    public var body: some View {
        NotificationSettingsContent(
            state: store.state,
            onToggle: { store.send(.toggle($0)) },
            onEnable: { store.send(.enableNotifications) },
            onRetry: { store.send(.retry) },
            onOpenPrivacy: onOpenPrivacy
        )
        .navigationTitle(SettingsText.title)
        .toolbarTitleDisplayMode(.inline)
        .consentNoticeAlert(store.state.notice) { store.send(.dismissNotice) }
        .onAppear { store.send(.appeared) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.send(.becameActive) }
        }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .saveFailed:
                    toast?.show(SettingsText.saveFailed, length: .short)
                case .openSystemSettings:
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        }
    }
}

struct NotificationSettingsContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: NotificationSettingsState
    let onToggle: (PushSettingKind) -> Void
    let onEnable: () -> Void
    let onRetry: () -> Void
    let onOpenPrivacy: () -> Void

    var body: some View {
        Group {
            if state.loadError != nil, state.settings == nil {
                ManyakLoadFailedView(
                    message: state.loadError == .accountSuspended
                        ? (state.loadError?.userMessage ?? SettingsText.loadFailed) : SettingsText.loadFailed,
                    onRetry: onRetry
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: theme.spacing.block) {
                        if state.isDeviceOff { deviceOffBanner }
                        row(
                            .service,
                            SettingsText.service,
                            SettingsText.serviceDescription,
                            state.settings?.servicePush
                        )
                        row(
                            .marketing,
                            SettingsText.marketing,
                            SettingsText.marketingDescription,
                            state.settings?.marketingPush
                        )
                        if state.settings?.marketingPush == true {
                            row(
                                .night,
                                SettingsText.night,
                                SettingsText.nightDescription,
                                state.settings?.marketingNightPush
                            )
                        }
                    }
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.vertical, theme.spacing.block)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private var deviceOffBanner: some View {
        HStack(spacing: theme.spacing.component) {
            Text(SettingsText.deviceOff)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            ManyakButton(SettingsText.enable, role: .neutral, action: onEnable)
        }
        .padding(theme.spacing.component)
        .background(theme.colors.backgroundNeutral, in: theme.shapes.card)
    }

    private func row(_ kind: PushSettingKind, _ label: String, _ description: String, _ value: Bool?) -> some View {
        let enabled = state.switchesEnabled
        let textColor = state.isDeviceOff ? theme.colors.textDisabled : theme.colors.text
        return HStack(alignment: .center, spacing: theme.spacing.component) {
            VStack(alignment: .leading, spacing: theme.spacing.hairline) {
                HStack(spacing: theme.spacing.inline) {
                    Text(label)
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(textColor)
                        .accessibilityHidden(true)
                    if kind == .marketing {
                        // 기기 알림이 꺼져 있어도 처리방침은 열 수 있습니다.
                        ManyakIconButton(
                            .externalLink,
                            accessibilityName: SettingsText.privacyPolicy,
                            scaledLike: theme.typography.bodyLarge,
                            tint: \.textSubtle,
                            action: onOpenPrivacy
                        )
                    }
                }
                Text(description)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(state.isDeviceOff ? theme.colors.textDisabled : theme.colors.textSubtle)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Toggle(
                    label,
                    isOn: Binding(get: { value }, set: { _ in onToggle(kind) })
                )
                .labelsHidden()
                .tint(theme.colors.backgroundBrandBold)
                .disabled(!enabled)
                .accessibilityLabel(label)
                .accessibilityHint(description)
            } else {
                ManyakSkeleton {
                    ManyakSkeletonBlock()
                        .frame(width: theme.sizes.control, height: theme.sizes.controlSmall)
                }
                .fixedSize()
            }
        }
    }
}

extension View {
    /// 광고와 야간 동의의 처리 결과 알림창입니다. 전송자, 일시, 처리 내용 세 줄과 확인입니다.
    public func consentNoticeAlert(_ notice: ConsentNotice?, onDismiss: @escaping () -> Void) -> some View {
        alert(
            SettingsText.noticeTitle,
            isPresented: Binding(get: { notice != nil }, set: { if !$0 { onDismiss() } }),
            presenting: notice
        ) { _ in
            // 확인을 누르면 알림창이 닫히며 위 바인딩이 `onDismiss`를 한 번 부릅니다.
            Button(SettingsText.noticeConfirm) {}
        } message: { notice in
            Text(verbatim: SettingsText.noticeLines(notice))
        }
    }
}

/// 광고 알림 재질문 시트입니다. 끌어내리기와 바깥 탭은 닫기와 같은 거절이고 저장 중에는 닫히지 않습니다.
public struct MarketingConsentSheet: View {
    @Environment(\.manyakTheme) private var theme

    private let isSubmitting: Bool
    private let onAccept: () -> Void
    private let onDecline: () -> Void

    public init(isSubmitting: Bool, onAccept: @escaping () -> Void, onDecline: @escaping () -> Void) {
        self.isSubmitting = isSubmitting
        self.onAccept = onAccept
        self.onDecline = onDecline
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(SettingsText.consentTitle)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                Text(SettingsText.consentDescription)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            VStack(spacing: theme.spacing.inline) {
                ManyakButton(SettingsText.consentAccept, isInProgress: isSubmitting, fillsWidth: true, action: onAccept)
                    .disabled(isSubmitting)
                ManyakTextButton(SettingsText.consentDecline, tone: .subtle, fillsWidth: true, action: onDecline)
                    .disabled(isSubmitting)
            }
        }
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.block)
        .manyakSheetContent(isLocked: isSubmitting, isDismissible: true)
    }
}

#Preview {
    var state = NotificationSettingsState()
    state.settings = PushSettings(servicePush: true, marketingPush: true, marketingNightPush: false)
    state.authorization = .denied
    return NotificationSettingsContent(state: state, onToggle: { _ in }, onEnable: {}, onRetry: {}, onOpenPrivacy: {})
        .manyakTheme()
}
