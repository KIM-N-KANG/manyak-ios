/// 채팅의 기기 설정입니다. 계정이 아니라 기기에 남아 로그아웃과 계정 전환에도 지우지 않습니다.
///
/// 방에 들어올 때 한 번 읽고 그 뒤로는 화면 상태가 기준입니다. 바꿀 때는 상태를 먼저 바꾸고 저장하므로
/// 저장 결과가 방금 고른 값을 되돌리지 않습니다.
public protocol ChatDevicePreferences: Sendable {
    var inputMode: ChatInputMode { get }
    func setInputMode(_ mode: ChatInputMode)
    /// AI 추천 입력입니다. 기본은 켬입니다.
    var choicesEnabled: Bool { get }
    func setChoicesEnabled(_ enabled: Bool)
    /// 실시간 이미지입니다. 기본은 끔입니다. 요청마다 이 값을 명시해 보냅니다.
    var realtimeImageEnabled: Bool { get }
    func setRealtimeImageEnabled(_ enabled: Bool)
    /// 정상으로 끝난 이어쓰기 하나를 더하고 더한 뒤의 누적 횟수를 돌려줍니다. 실시간 이미지 안내를 기기에서 한 번만 판정하는 데 씁니다.
    /// 기록하지 못하면 `nil`이고 안내를 열지 않습니다. 기기 suite 자체를 열지 못하는 경우는 앱 조립 단계가 맡습니다.
    func recordCompletedTurn() -> Int?
    /// 첫 채팅 투어를 이 기기에서 연 적이 있습니다. 투어를 여는 순간 기록하고 끝까지 보지 않아도 다시 열지 않습니다.
    var tourSeen: Bool { get }
    func markTourSeen()
    /// 추천 입력 위의 사용 안내를 이 기기에서 보인 적이 있습니다. 보인 방에서는 그대로 두고 다음 진입부터 숨깁니다.
    var choicesHintSeen: Bool { get }
    func markChoicesHintSeen()
}
