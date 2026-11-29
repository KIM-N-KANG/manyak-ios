import ManyakDesignSystem
import ManyakLegal
import ManyakNavigation
import SwiftUI

/// 탭 스택에 쌓는 화면을 라우트 값으로 고르는 조립 지점입니다.
///
/// 기능 작업은 자기 라우트의 자리 표시를 기능 화면으로 바꾸고 화면이 받는 이동 콜백을 `navigator`에서 꺼내 넘깁니다.
/// 새 화면은 `ManyakNavigation`의 `Route`에 경우를 더한 뒤 여기에 연결합니다. 하단 탭은 셸이 숨깁니다.
struct RouteScreen: View {
    let route: Route
    let services: AppServices
    let navigator: TabNavigator

    var body: some View {
        switch route {
        case .legal(let document):
            LegalDocumentScreen(document: document, links: services.links, analytics: services.analytics)
        default:
            RoutePlaceholder()
        }
    }
}

/// 기능 화면이 들어오기 전의 하위 화면입니다. 시스템 뒤로 버튼만 있습니다.
private struct RoutePlaceholder: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        theme.colors.surface
            .ignoresSafeArea()
            .toolbarTitleDisplayMode(.inline)
    }
}
