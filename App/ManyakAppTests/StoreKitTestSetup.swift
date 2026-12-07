import Foundation
import StoreKitTest
import Testing

/// 테스트 세션이 읽는 로컬 StoreKit 구성 파일입니다. 앱 번들에는 넣지 않습니다.
enum StoreKitTestConfiguration {
    static let url = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Config/Manyak.storekit")
}

/// 시뮬레이터의 StoreKit 서비스에 이 앱의 테스트 구성을 남기기만 합니다. `scripts/test-app.sh`가 다른 테스트보다 먼저 따로 실행합니다.
///
/// StoreKit 서비스는 앱 프로세스가 연결을 만들 때 그 앱의 테스트 구성이 있는지 보고 연결의 환경을 정합니다.
/// 새로 설치한 앱은 구성이 없어, 같은 프로세스에서 테스트 세션을 만들어도 이미 만든 연결은 Sandbox에 남고 결제가 실제
/// Apple 계정 로그인 창에서 멈춥니다. 구성을 남긴 뒤 새로 시작한 프로세스는 처음부터 로컬 구성 파일만 씁니다.
@Suite("StoreKit 테스트 구성 등록")
struct StoreKitTestSetup {
    @Test("로컬 구성 파일로 테스트 세션을 만든다")
    func registerConfiguration() throws {
        _ = try SKTestSession(contentsOf: StoreKitTestConfiguration.url)
    }
}
