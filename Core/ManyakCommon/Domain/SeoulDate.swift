import Foundation

/// 서버 판정과 같은 `Asia/Seoul` 날짜입니다. 사용자 달력, 지역 설정과 기기 시간대에 영향받지 않습니다.
public enum SeoulDate {
    /// `YYYY-MM-DD`. 서버 시각 문자열의 앞 열 글자를 잘라 쓰면 한국 시각 자정부터 오전 9시까지가 전날이 됩니다.
    public static func dayString(from date: Date) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let year = day.year ?? 0
        let month = day.month ?? 0
        let dayOfMonth = day.day ?? 0
        return String(format: "%04ld-%02ld-%02ld", year, month, dayOfMonth)
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        // 시간대 식별자는 고정 문자열이라 항상 있습니다.
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .gmt
        return calendar
    }()
}
