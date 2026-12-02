import ManyakDesignSystem
import ManyakLegal
import ManyakLogin
import ManyakNavigation
import SwiftUI

/// 비로그인 루트입니다. 로그인 화면 위에 법적 문서를 쌓고 시스템 뒤로 버튼으로 돌아옵니다.
struct LoginGraph: View {
    @Environment(\.manyakTheme) private var theme
    let services: AppServices
    /// 동의 시트가 로그인 화면을 덮고 있는지입니다.
    let isUnderSheet: Bool
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            LoginScreen(
                signIn: services.signIn,
                gate: services.gate,
                analytics: services.analytics,
                signupReward: services.creditPolicy.policy?.signupReward,
                onOpenLegalDocument: { path.append(.legal($0)) }
            )
            // 시스템 시트는 내용 높이에서 아래 화면을 비춥니다. 다크로 고정한 로그인 화면 위의 라이트 시트는 회색으로 비치고
            // 카카오 노랑까지 비쳐 시트 안 안내 글자가 읽히지 않습니다. 시트가 덮는 동안 앱 모양의 바탕으로 가려
            // 저장 세션의 시작 화면 위 시트와 같은 바탕 위에 둡니다.
            .overlay {
                theme.colors.surface
                    .ignoresSafeArea()
                    .opacity(isUnderSheet ? 1 : 0)
                    .animation(
                        isUnderSheet
                            ? .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
                            : .easeIn(duration: Double(theme.motion.elementExitMillis) / 1000),
                        value: isUnderSheet
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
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
