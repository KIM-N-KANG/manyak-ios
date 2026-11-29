import Foundation
import ManyakAuth

extension SessionEndNotice {
    /// 로그인 화면이 가입 혜택 배지 위에 보이는 안내입니다. 안내를 보이는 화면이 로그인 화면뿐이라 이 타깃이 문구를 가집니다.
    var message: String {
        switch self {
        case .reauthenticationRequired:
            String(localized: "session_ended_reauthentication_required", bundle: .module)
        case .accountSuspended:
            String(localized: "session_ended_account_suspended", bundle: .module)
        case .tokenPersistenceFailed:
            String(localized: "session_ended_token_persistence_failed", bundle: .module)
        case .signupExpired:
            String(localized: "signup_ended_expired", bundle: .module)
        case .signupOutdated:
            String(localized: "signup_ended_outdated", bundle: .module)
        }
    }
}
