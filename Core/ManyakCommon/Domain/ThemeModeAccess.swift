/// 테마 선택을 읽고 바꾸는 포트입니다. 마이의 테마 변경이 쓰고 앱 타깃이 화면에 적용합니다.
///
/// 선택은 기기 귀속 값이라 로그아웃 정리 대상이 아닙니다.
public protocol ThemeModeAccess: Sendable {
    /// 저장한 선택입니다. 저장한 적이 없거나 읽지 못하면 `system`입니다.
    var themeMode: ThemeMode { get }
    func setThemeMode(_ mode: ThemeMode)
    /// 지금 선택을 먼저 한 번 내고 바뀔 때마다 냅니다.
    func themeModes() -> AsyncStream<ThemeMode>
}
