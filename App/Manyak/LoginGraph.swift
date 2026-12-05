import ManyakLegal
import ManyakLogin
import ManyakNavigation
import SwiftUI

/// 비로그인 루트입니다. 로그인 화면 위에 법적 문서를 쌓고 시스템 뒤로 버튼으로 돌아옵니다.
struct LoginGraph: View {
    let services: AppServices
    /// 동의 시트가 화면에 있는지입니다. 로그인 화면이 시트 뒤를 가립니다.
    let isUnderSheet: Bool
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            LoginScreen(
                signIn: services.signIn,
                gate: services.gate,
                analytics: services.analytics,
                signupReward: services.creditPolicy.policy?.signupReward,
                isUnderSheet: isUnderSheet,
                onOpenLegalDocument: { path.append(.legal($0)) }
            )
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                if case .legal(let document) = route {
                    LegalDocumentScreen(document: document, links: services.links, analytics: services.analytics)
                        // 메인 셸의 하위 화면(`RouteScreen`)처럼 제목을 뒤로 버튼 바로 오른쪽에 둡니다.
                        .toolbarRole(.editor)
                }
            }
        }
        #if DEBUG
            // 화면을 누를 도구 없이 로그인 그래프의 문서 화면을 확인합니다.
            .task {
                if UserDefaults.standard.bool(forKey: "debugOpenTerms") {
                    path = [.legal(.terms)]
                }
            }
        #endif
    }
}
