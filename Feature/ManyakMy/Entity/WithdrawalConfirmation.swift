/// 탈퇴 전에 모두 확인해야 하는 네 항목입니다. 표시 순서입니다.
public enum WithdrawalConfirmation: CaseIterable, Hashable, Sendable {
    case credit
    case library
    case published
    case socialLogin
}
