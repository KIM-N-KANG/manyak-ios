/// 탈퇴한 회원의 제작 데이터를 기기에서 지우는 포트입니다. 구현은 제작 기능이 가지고 앱이 탈퇴 성공 뒤 부릅니다.
public protocol CreationDataRemoval: Sendable {
    /// 그 회원이 소유한 제작 기록을 모두 지웁니다. 한 번만 시도하며 실패해도 탈퇴와 세션 종료를 막지 않습니다.
    func removeCreationData(ownerId: String) async -> Bool
}
