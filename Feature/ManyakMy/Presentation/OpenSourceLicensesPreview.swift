#if DEBUG
    import SwiftUI

    /// 오픈소스 라이선스 확인용 화면입니다. 앱 번들에 빌드 단계가 만든 목록을 그대로 씁니다. 출시 빌드에는 들어가지 않습니다.
    public struct OpenSourceLicensesPreview: View {
        public init() {}

        public var body: some View {
            NavigationStack {
                OpenSourceLicensesScreen(licenses: OpenSourceLicense.bundled())
            }
        }
    }
#endif
