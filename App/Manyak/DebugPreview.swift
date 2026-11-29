#if DEBUG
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
            }
        }
    }
#endif
