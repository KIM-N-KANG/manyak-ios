import ManyakCommon

/// 홈 섹션 하나입니다. 관리자가 켠 섹션이 없으면 서버가 주는 기본 섹션은 `id`가 없습니다.
public struct HomeSection: Equatable, Sendable, Identifiable {
    public let serverId: String?
    public let name: String
    public let stories: [StorySummary]
    /// 화면 안에서 섹션을 가르는 값입니다. 기본 섹션은 이름과 순번으로 가릅니다.
    public let id: String

    public init(serverId: String?, name: String, stories: [StorySummary], position: Int) {
        self.serverId = serverId
        self.name = name
        self.stories = stories
        id = serverId ?? "default/\(position)/\(name)"
    }
}
