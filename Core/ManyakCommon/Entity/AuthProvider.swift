/// 소셜 로그인 제공자. 원시 값은 서버 경로와 연동 목록에 쓰는 소문자 이름입니다.
public enum AuthProvider: String, Sendable, CaseIterable {
    case google
    case kakao
}
