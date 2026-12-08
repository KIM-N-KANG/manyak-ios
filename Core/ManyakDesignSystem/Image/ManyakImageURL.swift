import Foundation

/// AI 본문의 인물과 장면 이미지 주소 검사입니다.
///
/// 본문 마커는 AI가 만든 글에서 오므로 주소를 그대로 믿으면 본문이 임의 호스트로 요청을 내보내는 통로가 됩니다.
/// 허용하지 않은 주소는 이미지로 요청하지 않습니다.
public enum ManyakImageURL {
    /// 허용한 인물 또는 장면 이미지 주소면 요청할 URL을, 아니면 `nil`을 돌려줍니다.
    public static func characterImage(_ string: String) -> URL? {
        guard
            let url = URL(string: string),
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.scheme == "https",
            components.user == nil,
            components.password == nil,
            components.port == nil,
            let host = components.host,
            allowedHosts.contains(host)
        else { return nil }
        let path = components.path
        guard allowedPathPrefixes.contains(where: { path.hasPrefix($0) && path.count > $0.count }) else { return nil }
        return url
    }

    /// 허용한 주소 가운데 오리지널 스토리의 장면 이미지인지 봅니다. 장면 이미지 마커는 뒤에 대사가 없습니다.
    public static func isSceneImage(_ string: String) -> Bool {
        guard let url = characterImage(string) else { return false }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.path.hasPrefix(scenePathPrefix) == true
    }

    private static let allowedHosts: Set<String> = ["cdn.manyak.app", "dev-cdn.manyak.app"]

    private static let scenePathPrefix = "/scenes/originals/"

    // 만든 스토리는 generated, 오리지널은 originals, 업로드한 인물은 uploaded, 채팅 중 만든 인물은
    // chat-images/{chatId}/ 아래에 올라갑니다. 오리지널 스토리의 장면 그림은 scenes/originals 아래에 있습니다.
    private static let allowedPathPrefixes = [
        "/characters/generated/",
        "/characters/originals/",
        "/characters/uploaded/",
        "/chat-images/",
        scenePathPrefix,
    ]
}
