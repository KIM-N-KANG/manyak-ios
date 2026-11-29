import ManyakAnalytics
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 이용약관과 개인정보 처리방침을 웹 페이지 그대로 보여 주는 화면입니다.
///
/// 로그인 그래프와 탭 스택에서는 라우터가 내비게이션 스택에 쌓고 시스템 뒤로 버튼으로 닫습니다.
/// 문서 경로만 화면 안에서 열고 외부 웹 링크는 앱 밖 브라우저로 넘기며 같은 사이트의 다른 화면과 다른 스킴은 열지 않습니다.
public struct LegalDocumentScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.openURL) private var openURL
    @State private var store: LegalDocumentStore
    private let document: LegalDocument
    private let links: LegalDocumentLinks

    public init(document: LegalDocument, links: LegalDocumentLinks, analytics: any AnalyticsTracking) {
        _store = State(wrappedValue: LegalDocumentStore(document: document, analytics: analytics))
        self.document = document
        self.links = links
    }

    public var body: some View {
        ZStack {
            LegalWebView(
                url: links.url(for: document),
                links: links,
                reloadToken: store.state.reloadToken,
                onFinished: { store.send(.pageFinished) },
                onFailed: { store.send(.pageFailed) },
                onExternal: openExternal
            )
            // 실패 안내가 덮는 동안 웹 보기가 VoiceOver 초점을 가져가지 않게 합니다.
            .accessibilityHidden(store.state.hasError)
            if store.state.hasError {
                ManyakLoadFailedView(message: String(localized: "legal_load_failed", bundle: .module)) {
                    store.send(.retry)
                }
                .background(theme.colors.surface)
            } else if store.state.isLoading {
                ManyakProgressView()
                    .manyakAppearsAfterDelay()
            }
        }
        .background(theme.colors.surface)
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(document.title)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .task { store.send(.appeared) }
    }

    private func openExternal(_ url: URL) {
        openURL(url) { accepted in
            if !accepted {
                toast?.show(String(localized: "legal_external_open_failed", bundle: .module), length: .short)
            }
        }
    }
}

/// 동의 시트 위에 전체 화면으로 여는 문서입니다. 닫기 버튼은 체크가 그대로인 시트로 돌아갑니다.
struct LegalDocumentCover: View {
    let document: LegalDocument
    let links: LegalDocumentLinks
    let analytics: any AnalyticsTracking
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            LegalDocumentScreen(document: document, links: links, analytics: analytics)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        ManyakIconButton(
                            .arrowBack,
                            accessibilityName: String(localized: "legal_back", bundle: .module),
                            action: onClose
                        )
                    }
                }
        }
    }
}

extension LegalDocument {
    var title: String {
        switch self {
        case .terms: String(localized: "legal_terms_title", bundle: .module)
        case .privacy: String(localized: "legal_privacy_title", bundle: .module)
        }
    }
}
