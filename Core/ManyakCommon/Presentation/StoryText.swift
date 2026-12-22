/// 여러 스토리 화면이 함께 쓰는 문구입니다.
public enum StoryText {
    /// 목록과 상세의 첫 조회 실패 안내입니다.
    public static var loadFailed: String {
        String(localized: "story_load_failed", bundle: .module)
    }

    /// 보던 내용을 둔 채 다시 읽기가 실패했을 때의 짧은 토스트입니다.
    public static var refreshFailed: String {
        String(localized: "story_refresh_failed", bundle: .module)
    }

    /// 차단한 작성자의 스토리로 새 채팅을 시작하지 못했을 때의 토스트입니다. 상세와 채팅방이 함께 씁니다.
    public static var chatStartAuthorBlocked: String {
        String(localized: "story_chat_start_author_blocked", bundle: .module)
    }
}
