/// 스토리 신고 사유입니다. 원시 값은 서버 enum 이름이며 요청과 분석 `reason`에 그대로 싣습니다.
public enum StoryReportReason: String, CaseIterable, Equatable, Sendable {
    /// 도배와 홍보
    case spam = "SPAM"
    /// 부적절한 내용
    case inappropriate = "INAPPROPRIATE"
    /// 기타
    case etc = "ETC"
}

/// 신고 시트를 연 화면입니다. 원시 값은 분석 `source` 값입니다.
public enum StoryReportSource: String, Equatable, Sendable {
    case storyDetail
    case studio
    case chatList
    case chat
}
