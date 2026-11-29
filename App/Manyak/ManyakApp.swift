import ManyakDesignSystem
import SwiftUI

@main
struct ManyakApp: App {
    // 앱 수명 동안 하나만 둡니다. 메인 셸과 조립 객체를 구현하면 그쪽으로 옮깁니다.
    private let imageLoader = ManyakImageLoader()
    @State private var toast = ManyakToastCenter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .manyakImageLoader(imageLoader)
                .manyakToastOverlay(toast)
                .manyakTheme()
        }
    }
}
