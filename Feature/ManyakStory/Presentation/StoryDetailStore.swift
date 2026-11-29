import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import Observation

public enum StoryDetailIntent: Sendable {
    /// 화면이 숨김에서 보임으로 바뀌었습니다. 처음에는 골격과 함께 읽고 위에 쌓인 화면에서 돌아오면 조용히 다시 읽습니다.
    case appeared
    case retry
    case selectStartSetting(id: String)
    case openThumbnail
    /// 인물 카드 이미지나 상황 설명 속 이미지입니다. 허용 주소를 통과하고 이 상세에 있는 그림만 엽니다.
    case openImage(URL)
    case closeImageViewer
}

public enum StoryDetailEvent: Sendable {
    case loadStarted
    case loaded(StoryDetail)
    case loadFailed(StoryDetailLoadError)
    case startSettingSelected(id: String)
    case imageViewerChanged(URL?)
}

public enum StoryDetailEffect: Equatable, Sendable {}

public enum StoryDetailLoadError: Equatable, Sendable {
    /// 없거나 읽을 수 없는 스토리입니다. 다시 시도를 두지 않습니다.
    case notFound
    case general
}

public struct StoryDetailState: Equatable, Sendable {
    public internal(set) var detail: StoryDetail?
    var loadError: StoryDetailLoadError?
    var isLoading = false
    var selectedStartSettingId: String?
    /// 열린 이미지 뷰어의 주소입니다. 저장소와 라우트에 넣지 않아 프로세스가 끝나면 다시 열리지 않습니다.
    var imageViewerURL: URL?

    var selectedStartSetting: StoryDetail.StartSetting? {
        detail?.startSettings.first { $0.id == selectedStartSettingId }
    }

    var content: StoryDetailContent {
        if detail != nil { return .detail }
        switch loadError {
        case .notFound: return .notFound
        case .general: return .failed
        case nil: return .loading
        }
    }
}

enum StoryDetailContent: Equatable {
    case loading
    case notFound
    case failed
    case detail
}

/// 스토리 상세의 Store입니다. 상세, 고른 시작 상황과 이미지 뷰어 주소를 메모리에 둡니다.
///
/// 상세 위에 쌓은 화면(채팅방, 페르소나 생성, 수정)에서 돌아오면 턴 수와 엔딩 이력이 바뀌었을 수 있어 다시 읽습니다.
/// 그릴 본문이 이미 있으면 골격과 실패 화면을 띄우지 않고 실패도 알리지 않습니다.
@MainActor
public final class StoryDetailStore: MviStore<StoryDetailIntent, StoryDetailEvent, StoryDetailState, StoryDetailEffect>
{
    private enum Work: Hashable {
        case load
    }

    private let storyId: String
    private let details: any StoryDetailSource
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public init(storyId: String, details: any StoryDetailSource, analytics: any AnalyticsTracking) {
        self.storyId = storyId
        self.details = details
        self.analytics = analytics
        super.init(initialState: StoryDetailState())
    }

    public override func handle(_ intent: StoryDetailIntent) async {
        switch intent {
        case .appeared:
            if !hasAppeared {
                hasAppeared = true
                analytics.track(.storyDetailViewed(storyId: storyId))
            }
            await awaitDispatchedEvents()
            load(showsProgress: state.detail == nil)
        case .retry:
            await awaitDispatchedEvents()
            guard state.loadError == .general, !isRunning(Work.load) else { return }
            load(showsProgress: true)
        case .selectStartSetting(let id):
            await awaitDispatchedEvents()
            guard state.selectedStartSettingId != id,
                state.detail?.startSettings.contains(where: { $0.id == id }) == true
            else { return }
            analytics.track(.storyDetailStartSettingSelected(storyId: storyId, startSettingId: id))
            dispatch(.startSettingSelected(id: id))
        case .openThumbnail:
            await awaitDispatchedEvents()
            guard let url = state.detail?.coverURL else { return }
            analytics.track(.storyDetailThumbnailClicked(storyId: storyId))
            dispatch(.imageViewerChanged(url))
        case .openImage(let url):
            await awaitDispatchedEvents()
            guard let detail = state.detail, ManyakImageURL.characterImage(url.absoluteString) != nil,
                detail.contains(imageURL: url)
            else { return }
            // 주변 인물의 그림일 때만 셉니다. 상황 설명 속 장면 그림은 열기만 합니다.
            if detail.characters.contains(where: { $0.imageURL == url.absoluteString }) {
                analytics.track(.storyDetailCharacterImageClicked(storyId: storyId))
            }
            dispatch(.imageViewerChanged(url))
        case .closeImageViewer:
            dispatch(.imageViewerChanged(nil))
        }
    }

    public override nonisolated static func reduce(
        _ state: StoryDetailState,
        _ event: StoryDetailEvent
    ) -> StoryDetailState {
        var state = state
        switch event {
        case .loadStarted:
            state.isLoading = true
            state.loadError = nil
        case .loaded(let detail):
            state.isLoading = false
            state.loadError = nil
            state.detail = detail
            // 갱신 전에 고른 시작 상황이 아직 있으면 두고, 사라졌거나 처음이면 첫 시작 상황을 고릅니다.
            if !detail.startSettings.contains(where: { $0.id == state.selectedStartSettingId }) {
                state.selectedStartSettingId = detail.startSettings.first?.id
            }
            // 다시 읽은 상세에서 열린 그림이 사라졌으면 뷰어를 닫습니다.
            if let url = state.imageViewerURL, !detail.contains(imageURL: url) {
                state.imageViewerURL = nil
            }
        case .loadFailed(let error):
            state.isLoading = false
            state.detail = nil
            state.loadError = error
            state.imageViewerURL = nil
        case .startSettingSelected(let id):
            state.selectedStartSettingId = id
        case .imageViewerChanged(let url):
            state.imageViewerURL = url
        }
        return state
    }

    /// 다시 읽기는 진행 중인 읽기를 새로 시작해 늦은 응답이 새 응답을 덮지 않게 합니다.
    private func load(showsProgress: Bool) {
        let details = details
        let storyId = storyId
        if showsProgress { dispatch(.loadStarted) }
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            switch try await details.storyDetail(id: storyId) {
            case .success(let detail):
                await output.send(.loaded(detail))
            case .failure(let error):
                // 본문이 있는 갱신의 실패는 알리지 않습니다.
                guard showsProgress else { return }
                await output.send(.loadFailed(Self.loadError(error)))
            }
        }
    }

    private nonisolated static func loadError(_ error: DomainError) -> StoryDetailLoadError {
        if case .server(404, _, _) = error { return .notFound }
        return .general
    }
}
