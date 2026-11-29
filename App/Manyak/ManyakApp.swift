import ManyakDesignSystem
import SwiftUI

@main
struct ManyakApp: App {
    init() {
        ManyakFonts.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .manyakTheme()
        }
    }
}
