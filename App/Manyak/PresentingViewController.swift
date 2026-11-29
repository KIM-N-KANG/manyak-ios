import UIKit

/// 제공자 SDK가 로그인 화면을 띄울 기준 화면을 찾습니다. 기능 화면과 Store는 UIKit 타입을 받지 않습니다.
enum PresentingViewController {
    /// 앞에 있는 창에서 가장 위에 띄운 화면입니다. 시트 위에서 로그인해도 시트 위에 띄웁니다.
    @MainActor
    static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController
        // 닫히는 중인 시트 위에는 띄울 수 없어 그 아래 화면에서 멈춥니다.
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
