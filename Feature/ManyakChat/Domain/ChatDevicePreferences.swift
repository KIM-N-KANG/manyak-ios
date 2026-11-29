/// 채팅의 기기 설정입니다. 계정이 아니라 기기에 남아 로그아웃과 계정 전환에도 지우지 않습니다.
///
/// 방에 들어올 때 한 번 읽고 그 뒤로는 화면 상태가 기준입니다. 바꿀 때는 상태를 먼저 바꾸고 저장하므로
/// 저장 결과가 방금 고른 값을 되돌리지 않습니다.
public protocol ChatDevicePreferences: Sendable {
    var inputMode: ChatInputMode { get }
    func setInputMode(_ mode: ChatInputMode)
}
