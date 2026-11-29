import SwiftUI
import WebKit

/// 법적 문서 한 장을 읽는 웹 보기입니다. 이동마다 `LegalDocumentLinks`의 규칙으로 열지, 앱 밖으로 넘길지, 막을지 정합니다.
struct LegalWebView: UIViewRepresentable {
    let url: URL
    let links: LegalDocumentLinks
    let reloadToken: Int
    let onFinished: () -> Void
    let onFailed: () -> Void
    let onExternal: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // 문서 열람에 쿠키와 저장소를 남길 이유가 없어 로그아웃 정리 대상도 만들지 않습니다.
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        // 읽기 전에는 화면 바탕이 비치게 합니다. 흰 판이 다크 화면 위에 번쩍이지 않습니다.
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        context.coordinator.load(in: webView, token: reloadToken)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.load(in: webView, token: reloadToken)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: LegalWebView
        private var loadedToken: Int?

        init(parent: LegalWebView) {
            self.parent = parent
        }

        func load(in webView: WKWebView, token: Int) {
            guard loadedToken != token else { return }
            loadedToken = token
            webView.load(URLRequest(url: parent.url))
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            let navigation = parent.links.navigation(to: url)
            guard let frame = navigationAction.targetFrame else {
                // 새 창으로 여는 링크입니다. 새 창을 만들지 않고 문서는 이 화면에서, 외부 웹은 브라우저에서 엽니다.
                switch navigation {
                case .document: webView.load(navigationAction.request)
                case .external: parent.onExternal(url)
                case .blocked: break
                }
                return .cancel
            }
            guard frame.isMainFrame else {
                return navigation == .document ? .allow : .cancel
            }
            // 리디렉션처럼 사용자가 누르지 않은 이동이 문서 밖으로 가면 앱 밖으로 넘기지 않고 읽기 실패로 보여 재시도를 둡니다.
            // 막기만 하면 이동 취소는 실패로 알려지지 않아 진행 표시가 끝나지 않습니다.
            if navigation != .document, navigationAction.navigationType != .linkActivated {
                parent.onFailed()
                return .cancel
            }
            switch navigation {
            case .document:
                return .allow
            case .external:
                parent.onExternal(url)
                return .cancel
            case .blocked:
                return .cancel
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
            parent.onFinished()
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
            fail(error)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation?,
            withError error: any Error
        ) {
            fail(error)
        }

        /// 웹 콘텐츠 프로세스가 끝나면 빈 화면이 남으므로 같은 문서를 다시 읽습니다. 첫 읽기 전에 끝났을 수 있어 주소로 읽습니다.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.load(URLRequest(url: parent.url))
        }

        private func fail(_ error: any Error) {
            // 새 이동이 앞 이동을 끊었거나 이동 검사로 막은 것은 실패가 아닙니다.
            let error = error as NSError
            let isInterrupted =
                (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
                || (error.domain == WKError.errorDomain && error.code == Self.frameLoadInterruptedByPolicyChange)
            guard !isInterrupted else { return }
            parent.onFailed()
        }

        /// WebKit의 `WebKitErrorFrameLoadInterruptedByPolicyChange`입니다. Swift에 공개된 상수가 없습니다.
        private static let frameLoadInterruptedByPolicyChange = 102
    }
}
