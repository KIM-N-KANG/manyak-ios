import Observation

/// 출석 보상 요청입니다. 충전 화면과 이프 부족 시트가 같은 구현을 씁니다. 구현은 `ManyakCredit`입니다.
public protocol AttendanceClaimer: Sendable {
    /// 잔액은 바꾸지 않습니다. 성공 뒤 호출자가 회원 정보를 다시 읽습니다.
    func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult>
}

/// 이프 내역 조회입니다. 충전 화면의 내역 탭과 채팅 메뉴가 같은 구현을 씁니다. 구현은 `ManyakCredit`입니다.
public protocol CreditTransactionReader: Sendable {
    /// `cursor`가 `nil`이면 첫 페이지입니다. 분류는 전체, 페이지 크기는 서버 기본값입니다.
    func transactions(
        after cursor: CreditHistoryCursor?
    ) async throws(CancellationError)
        -> DomainResult<CreditTransactionPage>
}

/// 앱 수명 동안 받아 둔 정책입니다. 화면은 조회를 시작하지 않고 지금 값만 읽습니다. 구현은 `ManyakCredit`입니다.
@MainActor
public protocol CreditPolicyAccess: AnyObject, Observable, Sendable {
    /// 받지 못했으면 `nil`입니다. 조회가 실패해도 받아 둔 값은 지우지 않습니다.
    var policy: CreditPolicy? { get }
}

/// 회원의 체험 사용량입니다. 구현은 `ManyakCredit`이고 로그아웃 정리에서 비웁니다.
@MainActor
public protocol TrialsAccess: AnyObject, Observable, Sendable {
    /// 받지 못했거나 정리 뒤면 `nil`입니다. 조회가 실패해도 받아 둔 값은 지우지 않습니다.
    var trials: Trials? { get }
    /// 채팅 턴 완료와 스토리 완성 확정 뒤 다시 읽습니다.
    func refresh() async throws(CancellationError)
}

/// 회원 정보의 잔액과 오늘 출석 여부입니다. 구현은 회원 정보의 기준 저장소를 가진 `ManyakMy`입니다.
@MainActor
public protocol MemberCreditAccess: AnyObject, Observable, Sendable {
    /// 회원이 아니거나 아직 받지 못했으면 `nil`입니다. 화면은 이 값을 0으로 바꿔 보이지 않습니다.
    var memberCredit: MemberCredit? { get }
    /// 서버에서 다시 읽습니다. 실패해도 세션을 바꾸지 않고 받아 둔 값을 유지합니다.
    /// 다시 읽기가 겹치면 나중에 시작한 요청의 결과를 먼저 시작한 요청의 늦은 응답으로 덮지 않습니다.
    func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit>
}
