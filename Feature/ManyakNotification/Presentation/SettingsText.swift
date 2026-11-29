import Foundation

/// 알림 설정과 광고 동의 문구입니다. 원본은 Android `feature/notification`의 문자열입니다.
enum SettingsText {
    static var title: String { String(localized: "notification_settings_title", bundle: .module) }
    static var deviceOff: String { String(localized: "notification_settings_disabled_notice", bundle: .module) }
    static var enable: String { String(localized: "notification_settings_enable", bundle: .module) }
    static var loadFailed: String { String(localized: "notification_settings_load_failed", bundle: .module) }
    static var saveFailed: String { String(localized: "notification_settings_save_failed", bundle: .module) }
    static var service: String { String(localized: "notification_settings_service", bundle: .module) }
    static var serviceDescription: String {
        String(localized: "notification_settings_service_description", bundle: .module)
    }
    static var marketing: String { String(localized: "notification_settings_marketing", bundle: .module) }
    static var marketingDescription: String {
        String(localized: "notification_settings_marketing_description", bundle: .module)
    }
    static var night: String { String(localized: "notification_settings_marketing_night", bundle: .module) }
    static var nightDescription: String {
        String(localized: "notification_settings_marketing_night_description", bundle: .module)
    }
    static var privacyPolicy: String {
        String(localized: "notification_settings_marketing_privacy_policy", bundle: .module)
    }

    static var consentTitle: String { String(localized: "notification_consent_title", bundle: .module) }
    static var consentDescription: String { String(localized: "notification_consent_description", bundle: .module) }
    static var consentAccept: String { String(localized: "notification_consent_accept", bundle: .module) }
    static var consentDecline: String { String(localized: "notification_consent_decline", bundle: .module) }
    static var deviceOffHint: String {
        String(localized: "notification_consent_device_disabled_hint", bundle: .module)
    }
    static var noticeTitle: String { String(localized: "notification_consent_notice_title", bundle: .module) }
    static var noticeConfirm: String { String(localized: "notification_consent_notice_confirm", bundle: .module) }

    /// 전송자, 일시, 처리 내용 세 줄입니다. 법이 요구하는 항목이라 줄이지 않습니다.
    static func noticeLines(_ notice: ConsentNotice) -> String {
        let sender = String(
            format: String(localized: "notification_consent_sender_line", bundle: .module),
            String(localized: "notification_consent_sender", bundle: .module)
        )
        let date = String(
            format: String(localized: "notification_consent_notice_at", bundle: .module),
            stamp(notice.at)
        )
        let result = String(
            format: String(localized: "notification_consent_notice_result", bundle: .module),
            change(notice.change)
        )
        return [sender, date, result].joined(separator: "\n")
    }

    private static func change(_ change: ConsentNotice.Change) -> String {
        switch change {
        case .marketingOn: String(localized: "notification_consent_notice_result_marketing_on", bundle: .module)
        case .marketingOff: String(localized: "notification_consent_notice_result_marketing_off", bundle: .module)
        case .nightOn: String(localized: "notification_consent_notice_result_night_on", bundle: .module)
        case .nightOff: String(localized: "notification_consent_notice_result_night_off", bundle: .module)
        }
    }

    /// 기기 달력이 불교력이나 일본력이어도 서기 연도로 적도록 그레고리력에 기기 시간대를 씁니다.
    static var deviceGregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// `yyyy.MM.dd HH:mm`, 기기 시간대입니다.
    static func stamp(_ date: Date, calendar: Calendar = deviceGregorian) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04ld.%02ld.%02ld %02ld:%02ld",
            parts.year ?? 0,
            parts.month ?? 0,
            parts.day ?? 0,
            parts.hour ?? 0,
            parts.minute ?? 0
        )
    }
}
