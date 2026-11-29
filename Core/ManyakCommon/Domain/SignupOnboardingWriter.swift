/// 신규 가입을 기록해 회원 화면이 가입 뒤 안내를 보이게 하는 계약입니다.
///
/// 안내를 가진 기능이 하나씩 구현하고 앱 타깃의 등록 배열에 넣습니다. 인증은 새 계정의 토큰을 저장한 같은 인증 작업에서
/// 등록된 구현을 모두 부릅니다. 안내는 필수 동의를 마친 뒤 회원 화면이 소비합니다.
public protocol SignupOnboardingWriter: Sendable {
    func markPending() async
}
