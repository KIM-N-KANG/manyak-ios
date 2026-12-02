/// 앱 화면의 라이트, 다크 선택입니다. 기본은 기기 설정을 따르는 `system`입니다.
///
/// 원시 값은 기기에 저장하는 값이라 출시 뒤 바꾸지 않습니다. Android와 같은 이름입니다.
public enum ThemeMode: String, CaseIterable, Sendable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"
}
