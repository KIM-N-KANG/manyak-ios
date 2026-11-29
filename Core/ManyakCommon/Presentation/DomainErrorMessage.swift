import Foundation

extension DomainError {
    /// 사용자에게 보일 문구입니다. 사용자가 스스로 닫은 제공자 로그인은 안내하지 않으므로 `nil`입니다.
    public var userMessage: String? {
        switch self {
        case .network:
            String(localized: "error_network", bundle: .module)
        case .serialization:
            String(localized: "error_server", bundle: .module)
        case .server:
            if isContentRejected {
                String(localized: "error_content_rejected", bundle: .module)
            } else {
                String(localized: "error_server", bundle: .module)
            }
        case .unauthorized:
            String(localized: "error_unauthorized", bundle: .module)
        case .accountSuspended:
            String(localized: "error_account_suspended", bundle: .module)
        case .providerCancelled:
            nil
        case .providerFailed:
            String(localized: "error_provider_failed", bundle: .module)
        case .providerNotConfigured:
            String(localized: "error_provider_not_configured", bundle: .module)
        case .unknown:
            String(localized: "error_unknown", bundle: .module)
        }
    }
}
