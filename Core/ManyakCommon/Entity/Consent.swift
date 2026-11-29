/// 가입과 회원 동의의 필수 항목입니다. 원시 값은 서버 본문의 필드 이름이고 선언 순서는 시트의 표시 순서입니다.
public enum ConsentItem: String, Sendable, CaseIterable {
    case age14
    case terms
    case privacy
}

/// 동의해야 하는 항목과 서버가 요구하는 문서 버전입니다. 제출할 때 이 버전을 그대로 보냅니다.
public struct RequiredConsent: Sendable, Equatable {
    public let item: ConsentItem
    public let version: String

    public init(item: ConsentItem, version: String) {
        self.item = item
        self.version = version
    }
}
