/// 현재 회원이 필수 동의를 모두 마쳤는지 서버에서 확인한 결과입니다.
///
/// 완료 여부는 메모리에만 두고 디스크에 남기지 않습니다. 프로세스를 새로 시작하거나 회원이 바뀌면 다시 확인할 때까지 `false`입니다.
/// 루트는 이 값이 `true`가 된 뒤에만 회원 화면을 만들고 외부 진입, 분석 식별과 푸시 등록을 시작합니다.
public protocol MemberConsent: Sendable {
    /// 지금 값부터 바뀔 때마다 받는 흐름입니다.
    func satisfactions() -> AsyncStream<Bool>
}
