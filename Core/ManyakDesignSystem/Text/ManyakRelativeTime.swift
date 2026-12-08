import Foundation

/// 카드의 상대 시각입니다. 웹과 같은 경계이고 기기 시간대의 달력 날짜로 어제와 며칠 전을 셉니다.
public enum ManyakRelativeTime: Equatable, Sendable {
    case justNow
    case minutes(Int)
    case hours(Int)
    case today
    case yesterday
    case days(Int)
    case date(String)

    public init(at date: Date, now: Date, calendar: Calendar = .current) {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        let dayGap =
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: date),
                to: calendar.startOfDay(for: now)
            ).day ?? 0
        switch minutes {
        case ..<1: self = .justNow
        case ..<60: self = .minutes(minutes)
        case ..<720: self = .hours(minutes / 60)
        default:
            switch dayGap {
            case ...0: self = .today
            case 1: self = .yesterday
            case 2..<7: self = .days(dayGap)
            default:
                let day = calendar.dateComponents([.year, .month, .day], from: date)
                self = .date(String(format: "%04ld-%02ld-%02ld", day.year ?? 0, day.month ?? 0, day.day ?? 0))
            }
        }
    }

    public var text: String {
        switch self {
        case .justNow: String(localized: "relative_time_just_now", bundle: .module)
        case .minutes(let value): String(format: String(localized: "relative_time_minutes", bundle: .module), value)
        case .hours(let value): String(format: String(localized: "relative_time_hours", bundle: .module), value)
        case .today: String(localized: "relative_time_today", bundle: .module)
        case .yesterday: String(localized: "relative_time_yesterday", bundle: .module)
        case .days(let value): String(format: String(localized: "relative_time_days", bundle: .module), value)
        case .date(let text): text
        }
    }
}
