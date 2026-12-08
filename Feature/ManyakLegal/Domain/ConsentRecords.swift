import ManyakCommon

/// 회원의 필수 동의 조회와 기록입니다. 정본은 서버이고 앱은 영속 완료 표시를 두지 않습니다.
protocol ConsentRecords: Sendable {
    func fetch() async throws(CancellationError) -> DomainResult<ConsentStatus>

    /// 동의한 항목의 버전만 기록합니다. 성공 응답은 기록한 뒤의 상태입니다.
    func record(_ consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<ConsentStatus>
}

extension DomainError {
    /// 보낸 버전이 현행이 아닙니다. 문서를 다시 보여 주고 동의를 받아야 하며 버전만 바꿔 다시 보내지 않습니다.
    var isConsentVersionMismatch: Bool {
        if case .server(400, "CONSENT_VERSION_MISMATCH", _) = self { return true }
        return false
    }
}
