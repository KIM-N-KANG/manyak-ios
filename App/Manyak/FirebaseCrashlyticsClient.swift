import FirebaseCore
import FirebaseCrashlytics
import Foundation
import ManyakAnalytics

/// 앱 시작 때 한 번 Firebase를 초기화한 증거입니다. 이 값이 있어야 Crashlytics를 씁니다.
struct ManyakFirebase: Sendable {
    private init() {}

    /// `GoogleService-Info.plist`가 번들에 있을 때만 초기화합니다. 파일이 없거나 읽지 못하면 `nil`이며
    /// Firebase를 쓰는 기능만 꺼진 채 앱은 실행됩니다. 앱 수명 조립 객체가 한 번만 부릅니다.
    /// 초기화 전에 `FirebaseApp.app()`으로 확인하면 SDK가 초기화되지 않았다는 오류 로그를 남기므로 확인하지 않습니다.
    @MainActor
    static func configure(bundle: Bundle = .main) -> ManyakFirebase? {
        guard let path = bundle.path(forResource: "GoogleService-Info", ofType: "plist"),
            let options = FirebaseOptions(contentsOfFile: path)
        else { return nil }
        FirebaseApp.configure(options: options)
        return ManyakFirebase()
    }
}

// Crashlytics는 SDK 안에서 호출을 직렬화하는 공유 인스턴스이고, `Analytics`도 잠금 안에서만 부릅니다.
final class FirebaseCrashlyticsClient: CrashlyticsClient, @unchecked Sendable {
    private let crashlytics = Crashlytics.crashlytics()

    /// Release만 수집합니다. 수집 설정은 기기에 남으므로 실행마다 다시 정하고, Debug에서 쌓인 보고는 지웁니다.
    init(_ firebase: ManyakFirebase, collectsReports: Bool) {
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
