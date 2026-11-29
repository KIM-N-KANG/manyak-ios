import ManyakAnalytics
import ManyakCommon
import ManyakNavigation

public enum LegalDocumentIntent: Sendable {
    /// 화면이 보였습니다. 진입 이벤트는 한 번만 보냅니다.
    case appeared
    case pageFinished
    case pageFailed
    case retry
}

public enum LegalDocumentEvent: Sendable {
    case loaded
    case failed
    case reloading
}

public struct LegalDocumentState: Equatable, Sendable {
    var isLoading = true
    var hasError = false
    /// 재시도할 때마다 올립니다. 웹 보기는 이 값이 바뀌면 문서를 다시 읽습니다.
    var reloadToken = 0
}

/// 법적 문서 화면 하나의 Store입니다. 어느 문서인지는 진입한 경로가 정합니다.
@MainActor
public final class LegalDocumentStore: MviStore<LegalDocumentIntent, LegalDocumentEvent, LegalDocumentState, Never> {
    private let document: LegalDocument
    private let analytics: any AnalyticsTracking
    private var hasTrackedView = false

    init(document: LegalDocument, analytics: any AnalyticsTracking) {
        self.document = document
        self.analytics = analytics
        super.init(initialState: LegalDocumentState())
    }

    public override func handle(_ intent: LegalDocumentIntent) async {
        switch intent {
        case .appeared:
            guard !hasTrackedView else { return }
            hasTrackedView = true
            analytics.track(.legalDocumentViewed(document))
        case .pageFinished:
            dispatch(.loaded)
        case .pageFailed:
            dispatch(.failed)
        case .retry:
            dispatch(.reloading)
        }
    }

    public override nonisolated static func reduce(
        _ state: LegalDocumentState,
        _ event: LegalDocumentEvent
    ) -> LegalDocumentState {
        var state = state
        switch event {
        case .loaded:
            state.isLoading = false
            state.hasError = false
        case .failed:
            state.isLoading = false
            state.hasError = true
        case .reloading:
            state.isLoading = true
            state.hasError = false
            state.reloadToken += 1
        }
        return state
    }
}

extension AnalyticsEvent {
    /// 화면은 하나지만 웹처럼 문서마다 이벤트를 나눠 같은 필터로 봅니다.
    static func legalDocumentViewed(_ document: LegalDocument) -> AnalyticsEvent {
        switch document {
        case .terms: AnalyticsEvent("client_terms_viewed")
        case .privacy: AnalyticsEvent("client_privacy_viewed")
        }
    }
}
