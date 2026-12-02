import ManyakCommon
import ManyakDesignSystem
import SwiftUI
import UIKit

/// 알림 설정입니다. 기기 알림이 꺼져 있으면 맨 위 묶음에 안내와 알림 켜기를 두고 스위치를 잠급니다.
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

/// 설정 앱과 같은 묶음 목록입니다. 기기 알림 안내, 세 스위치, 처리방침 행을 각자의 묶음에 둡니다.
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
                List {
                    if state.isDeviceOff { deviceOffSection }
                    Section {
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
                    Section {
                        // 기기 알림이 꺼져 있어도 처리방침은 열 수 있습니다. 기본 스타일이라 시스템 목록이 행 눌림을 줍니다.
                        Button(action: onOpenPrivacy) {
                            HStack(spacing: theme.spacing.component) {
                                Text(SettingsText.privacyPolicy)
                                    .manyakTextStyle(theme.typography.bodyLarge)
                                    .foregroundStyle(theme.colors.text)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Image(ManyakIcon.chevronRight)
                                    .resizable()
                                    .renderingMode(.template)
                                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyLarge)
                                    .foregroundStyle(theme.colors.textSubtlest)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .listRowBackground(theme.colors.surfaceRaised)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private var deviceOffSection: some View {
        Section {
            Text(SettingsText.deviceOff)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.text)
                .listRowBackground(theme.colors.surfaceRaised)
            Button(action: onEnable) {
                Text(SettingsText.enable)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textBrand)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .listRowBackground(theme.colors.surfaceRaised)
        }
    }

    /// 라벨과 설명을 스위치의 라벨로 두어 VoiceOver가 행 하나로 라벨, 설명, 켜짐 상태를 읽습니다.
    @ViewBuilder
    private func row(_ kind: PushSettingKind, _ label: String, _ description: String, _ value: Bool?) -> some View {
        let labels = VStack(alignment: .leading, spacing: theme.spacing.hairline) {
            Text(label)
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(state.isDeviceOff ? theme.colors.textDisabled : theme.colors.text)
            Text(description)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(state.isDeviceOff ? theme.colors.textDisabled : theme.colors.textSubtle)
        }
        Group {
            if let value {
                Toggle(isOn: Binding(get: { value }, set: { _ in onToggle(kind) })) { labels }
                    .tint(theme.colors.backgroundBrandBold)
                    .disabled(!state.switchesEnabled)
            } else {
                HStack(spacing: theme.spacing.component) {
                    labels.frame(maxWidth: .infinity, alignment: .leading)
                    ManyakSkeleton {
                        ManyakSkeletonBlock()
                            .frame(width: theme.sizes.control, height: theme.sizes.controlSmall)
                    }
                    .fixedSize()
                }
            }
        }
        .listRowBackground(theme.colors.surfaceRaised)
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

extension View {
    /// 광고 알림 재질문 알림창입니다. `isAsking`이 `true`인 동안 띄우고 취소는 거절, 받기는 동의입니다.
    ///
    /// 받기를 누르면 저장하는 동안 알림창이 내려가 있고, 저장에 실패해 다시 묻는 차례가 되면 다시 뜹니다.
    /// - Parameter attempt: 묻는 차례의 번호입니다. 바뀌면 `isAsking`이 그대로 `true`여도 알림창을 다시 띄웁니다.
    public func marketingConsentAlert(
        isAsking: Bool,
        attempt: Int,
        onAccept: @escaping () -> Void,
        onDecline: @escaping () -> Void
    ) -> some View {
        modifier(MarketingConsentAlert(isAsking: isAsking, attempt: attempt, onAccept: onAccept, onDecline: onDecline))
    }
}

private struct MarketingConsentAlert: ViewModifier {
    let isAsking: Bool
    let attempt: Int
    let onAccept: () -> Void
    let onDecline: () -> Void

    // 알림창은 버튼을 누르면 스스로 내려가며 바인딩을 끕니다. 그 끄기를 거절로 읽지 않도록 표시 상태를 따로 둡니다.
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .manyakConfirmationAlert(
                SettingsText.consentTitle,
                isPresented: $isPresented,
                message: SettingsText.consentDescription,
                confirmLabel: SettingsText.consentAccept,
                onCancel: onDecline,
                onConfirm: onAccept
            )
            // 저장이 곧바로 실패하면 묻는 중이 바뀌지 않은 것처럼 보이므로 차례 번호도 함께 봅니다.
            .onChange(of: isAsking ? attempt : nil, initial: true) { _, asking in
                isPresented = asking != nil
            }
    }
}

#Preview {
    var state = NotificationSettingsState()
    state.settings = PushSettings(servicePush: true, marketingPush: true, marketingNightPush: false)
    state.authorization = .denied
    return NotificationSettingsContent(state: state, onToggle: { _ in }, onEnable: {}, onRetry: {}, onOpenPrivacy: {})
        .manyakTheme()
}
