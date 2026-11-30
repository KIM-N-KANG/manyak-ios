#if DEBUG
    import ManyakDesignSystem
    import ManyakMy
    import SwiftUI

    /// 앱 셸과 라우터가 붙기 전의 화면을 실제 앱 창에서 바로 띄우는 Debug 전용 진입입니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 실행 인자 `-debugPreview <이름>`으로 고르면 로그인과 시작 판정 없이 그 확인 화면을 루트에 둡니다.
    /// 화면마다의 상태는 각 확인 화면의 실행 인자(`-myScenario`, `-personaScenario` 등)로 고릅니다.
    enum DebugPreview: String {
        case my
        case profileEdit
        case persona
        case invite
        case withdrawal
        case feedback
        case licenses
        case imageViewer
        case components

        static var launched: DebugPreview? {
            UserDefaults.standard.string(forKey: "debugPreview").flatMap(DebugPreview.init(rawValue:))
        }

        @ViewBuilder
        var screen: some View {
            switch self {
            case .my: MyScreenPreview()
            case .profileEdit: ProfileEditPreview()
            case .persona: PersonaPreview()
            case .invite: InvitePreview()
            case .withdrawal: WithdrawalPreview()
            case .feedback: FeedbackPreview()
            case .licenses: OpenSourceLicensesPreview()
            case .imageViewer: ImageViewerThemePreview()
            case .components: ManyakComponentPreview()
            }
        }
    }

    /// 이미지 뷰어를 열었다 닫은 뒤에도 앱의 테마 선택이 남는지 보는 화면입니다. 누르기 도구 없이 확인하도록
    /// 4초 뒤 뷰어를 열고 6초 뒤 닫습니다. `-debugSteps themeLight`와 기기 다크 모드를 함께 씁니다.
    private struct ImageViewerThemePreview: View {
        @Environment(\.manyakTheme) private var theme
        @State private var url: URL?

        var body: some View {
            Text(verbatim: "Theme check")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.colors.surface)
                .foregroundStyle(theme.colors.text)
                .manyakImageViewer(url: url) { url = nil }
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    url = URL(string: "https://dev-cdn.manyak.app/characters/originals/preview.webp")
                    try? await Task.sleep(for: .seconds(2))
                    url = nil
                }
        }
    }
#endif
