/// 소셜 로그인 제공자. 원시 값은 서버 경로와 연동 목록에 쓰는 소문자 이름이고 case 순서는 서버 연동 목록의 순서입니다.
public enum AuthProvider: String, Sendable, CaseIterable {
    case google
    case kakao
    case apple
}
