import Foundation
import ManyakCommon
import ManyakNetwork

/// 회원의 출석과 이프 내역 요청입니다. 충전 화면, 부족 시트와 채팅 메뉴가 앱에 하나인 이 구현을 함께 씁니다.
///
/// 오류는 기본 변환을 따릅니다. 정지 계정의 출석은 403이라 `accountSuspended`입니다.
public struct CreditAPI: AttendanceClaimer, CreditTransactionReader {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult> {
        try await client.send(HTTPRequest(.post, "users/me/credits/attendance"), decoding: AttendanceDTO.self)
            .map(\.entity)
    }

    public func transactions(
        after cursor: CreditHistoryCursor?
    ) async throws(CancellationError)
        -> DomainResult<CreditTransactionPage>
    {
        let query = cursor.map { [URLQueryItem(name: "cursor", value: $0.value)] } ?? []
        return try await client.send(
            HTTPRequest(.get, "users/me/credits/transactions", query: query),
            decoding: CreditTransactionPageDTO.self
        )
        .map(\.entity)
    }
}
