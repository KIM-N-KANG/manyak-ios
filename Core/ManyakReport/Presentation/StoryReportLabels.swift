import Foundation

/// 신고를 여는 쪽이 쓰는 문구입니다.
public enum StoryReportLabels {
    /// 옵션 메뉴의 "신고하기"입니다.
    public static var action: String {
        String(localized: "story_report_action", bundle: .module)
    }
}
