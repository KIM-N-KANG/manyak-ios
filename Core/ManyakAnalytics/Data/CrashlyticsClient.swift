import FirebaseCore
import FirebaseCrashlytics
import Foundation

/// Crashlytics SDK 경계입니다. 테스트는 이 경계를 Fake로 바꿔 남기는 값을 확인합니다.
protocol CrashlyticsClient: AnyObject, Sendable {
    /// `nil`은 사용자 연결을 해제합니다.
    func setUserId(_ userId: String?)
    func setCustomValue(_ value: String, forKey key: String)
    func log(_ message: String)
    func record(_ report: NonFatalReport)
}

/// non-fatal 하나입니다. 같은 종류와 상태 코드끼리 묶여 보입니다.
struct NonFatalReport: Hashable, Sendable {
    /// `DomainError`의 고정 문자열입니다.
    let errorType: String
    let status: Int?
    /// 실패한 그 요청의 응답 값입니다. 이 보고에만 싣습니다.
    let requestId: String?
}

/// 앱 타깃이 시작 때 한 번 Firebase를 초기화한 증거입니다. 이 값이 있어야 Crashlytics를 씁니다.
public struct ManyakFirebase: Sendable {
    private init() {}

    /// `GoogleService-Info.plist`가 번들에 있을 때만 초기화합니다. 파일이 없거나 읽지 못하면 `nil`이며
    /// Firebase를 쓰는 기능만 꺼진 채 앱은 실행됩니다. 여러 번 불러도 한 번만 초기화합니다.
    @MainActor
    public static func configure(bundle: Bundle = .main) -> ManyakFirebase? {
        if FirebaseApp.app() != nil { return ManyakFirebase() }
        guard let path = bundle.path(forResource: "GoogleService-Info", ofType: "plist"),
            let options = FirebaseOptions(contentsOfFile: path)
        else { return nil }
        FirebaseApp.configure(options: options)
        return ManyakFirebase()
    }
}

// Crashlytics는 SDK 안에서 호출을 직렬화하는 공유 인스턴스이고, 어댑터도 잠금 안에서만 부릅니다.
final class FirebaseCrashlyticsClient: CrashlyticsClient, @unchecked Sendable {
    private let crashlytics = Crashlytics.crashlytics()

    /// Release만 수집합니다. 수집 설정은 기기에 남으므로 실행마다 다시 정하고, Debug에서 쌓인 보고는 지웁니다.
    init(collectsReports: Bool) {
        crashlytics.setCrashlyticsCollectionEnabled(collectsReports)
        if !collectsReports {
            crashlytics.deleteUnsentReports()
        }
    }

    func setUserId(_ userId: String?) {
        crashlytics.setUserID(userId)
    }

    func setCustomValue(_ value: String, forKey key: String) {
        crashlytics.setCustomValue(value, forKey: key)
    }

    func log(_ message: String) {
        crashlytics.log(message)
    }

    func record(_ report: NonFatalReport) {
        let error = NSError(domain: "app.manyak.\(report.errorType)", code: report.status ?? 0)
        let userInfo = report.requestId.map { ["request_id": $0] }
        crashlytics.record(error: error, userInfo: userInfo)
    }
}
