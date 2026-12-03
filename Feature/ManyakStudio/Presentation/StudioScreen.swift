import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation
import SwiftUI

/// 제작 탭 루트입니다. "진행 중"(만들던 스토리와 검수 제출본)과 "내 스토리"(완성 요청과 완성된 스토리) 두 구역을 둡니다.
///
/// 탭 루트 헤더와 오른쪽 버튼 줄은 앱이 다른 탭과 같은 방식으로 붙입니다. 만들기 글자 버튼(`StudioCreateButton`)과
/// 그 버튼을 둘지(`StudioStore.showsCreateButton`)는 이 타깃이 정하고 앱이 탭 전용 버튼 자리에 둡니다.
/// `refreshToken`이 바뀌면 보이는지와 관계없이 목록을 바로 다시 읽습니다.
/// 카드의 더보기와 길게 누르기는 옵션 시트이고 카드를 왼쪽으로 밀면 삭제하기(검토 중 제출본은 등록 취소)가 나옵니다.
public struct StudioScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: StudioStore
    /// 옵션 시트에 주는 대상입니다. Store 상태는 늦게 바뀌므로 끌어내린 직후 시트를 다시 띄우지 않게 바로 바뀌는 값을 줍니다.
    @State private var optionsTarget: StudioCard?
    /// 알림창이 닫히는 동안에도 마지막 문구를 둡니다.
    @State private var confirmation: StudioDeleteConfirmation?
    private let refreshToken: Int
    private let onCreate: () -> Void
    private let onResume: (CreationDraftSummary) -> Void
    private let onOpenStory: (String) -> Void
    private let onOpenSubmission: (String) -> Void
    private let onEditStory: (String) -> Void
    private let onOpenHome: () -> Void

    /// - Parameters:
    ///   - onOpenHome: 첫 진입 안내의 "오리지널 스토리 보기"입니다. 탭 바에서 홈을 고른 것처럼 홈 탭으로 갑니다.
    public init(
        store: StudioStore,
        refreshToken: Int,
        onCreate: @escaping () -> Void,
        onResume: @escaping (CreationDraftSummary) -> Void,
        onOpenStory: @escaping (String) -> Void,
        onOpenSubmission: @escaping (String) -> Void,
        onEditStory: @escaping (String) -> Void,
        onOpenHome: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.refreshToken = refreshToken
        self.onCreate = onCreate
        self.onResume = onResume
        self.onOpenStory = onOpenStory
        self.onOpenSubmission = onOpenSubmission
        self.onEditStory = onEditStory
        self.onOpenHome = onOpenHome
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .modifier(StudioCardOverlays(store: store, optionsTarget: $optionsTarget, confirmation: $confirmation))
            // 조건이 바뀌면 작업이 취소되어 기다리던 단계를 열지 않습니다.
            .task(id: store.state.tutorialScreen) { await store.tutorial.drive(screen: store.state.tutorialScreen) }
            .manyakTutorialDialog(
                store.tutorial.stage == .completing ? tutorialContent : nil,
                onPrimary: {
                    store.tutorial.primary()
                    onOpenHome()
                },
                onSecondary: { store.tutorial.secondary() }
            )
            .onAppear { store.send(.appeared) }
            .onDisappear { store.send(.disappeared) }
            .onChange(of: scenePhase) { _, phase in store.send(.foregroundChanged(isActive: phase == .active)) }
            .onChange(of: refreshToken) { store.send(.refreshRequested) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .openCreate: onCreate()
                    case .resume(let draft): onResume(draft)
                    case .openStory(let storyId): onOpenStory(storyId)
                    case .openSubmission(let submissionId): onOpenSubmission(submissionId)
                    case .editStory(let storyId): onEditStory(storyId)
                    case .showMessage(let message): toast?.show(StudioText.message(message), length: .short)
                    }
                }
            }
    }

    private var tutorialContent: ManyakTutorialDialogContent {
        ManyakTutorialDialogContent(
            message: StudioText.tutorialCompleting,
            primary: StudioText.tutorialOriginals,
            secondary: StudioText.tutorialClose
        )
    }

    @ViewBuilder
    private var content: some View {
        switch store.state.content {
        case .loading:
            // 골격 카드가 화면보다 길어도 헤더 아래에서 시작하도록 스크롤 안에 둡니다. 밖에 두면 넘친 높이만큼
            // 위아래로 밀려 상태 막대 밑까지 올라갑니다.
            ScrollView {
                ManyakSkeleton {
                    VStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() }
                    }
                }
            }
            .scrollDisabled(true)
            .accessibilityElement()
            .accessibilityLabel(StudioText.loading)
        case .failed:
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
        case .empty:
            ManyakContentUnavailableView(StudioText.empty)
        case .list:
            StudioListView(
                state: store.state,
                send: { store.send($0) },
                openOptions: { card in
                    optionsTarget = card
                    store.send(.card(.openOptions(card)))
                }
            )
            .manyakRefreshable { [store] in await pullToRefresh(store) }
        }
    }
}

/// 제작 탭 헤더의 만들기 글자 버튼입니다. 앱이 헤더 오른쪽 끝의 알림 버튼 왼쪽에 따로 두고, 목록 상태로 들고 나는지는
/// `StudioStore.showsCreateButton`을 따릅니다.
public struct StudioCreateButton: View {
    private let store: StudioStore

    public init(store: StudioStore) {
        self.store = store
    }

    public var body: some View {
        ManyakToolbarTextButton(StudioText.createStoryShort) { store.send(.createTapped) }
            .accessibilityLabel(StudioText.createStory)
    }
}

extension StudioStore {
    /// 헤더에 만들기 버튼을 둘지입니다. 기기 진행이 있으면 서버 목록 오류에도 두고, 그 밖의 첫 조회와 오류에는 숨깁니다.
    public var showsCreateButton: Bool { state.showsCreateButton }
}

/// 옵션 시트, 삭제 확인 알림창과 신고 시트입니다.
private struct StudioCardOverlays: ViewModifier {
    let store: StudioStore
    @Binding var optionsTarget: StudioCard?
    @Binding var confirmation: StudioDeleteConfirmation?

    func body(content: Content) -> some View {
        let state = store.state
        // 알림창이 처음 뜨는 갱신에서도 지금 카드의 문구를 쓰고, 닫히는 동안에는 마지막 문구를 둡니다.
        let shown = state.pendingDelete.map(StudioDeleteConfirmation.init) ?? confirmation
        content
            // 고른 항목은 시트가 다 닫힌 뒤 처리하므로 삭제 확인 알림창이나 신고 시트와 겹치지 않습니다.
            .manyakOptionsSheet(
                for: $optionsTarget,
                kind: { $0.kind },
                title: { $0.title },
                options: { $0.sheetOptions(isDeleting: store.state.deletingCardId != nil) },
                // 시트가 다 닫힌 뒤에 Store의 대상을 비웁니다. 닫히는 동안 첫 진입 안내가 열리지 않고,
                // 고른 항목의 알림창이나 신고 시트가 먼저 Store에 들어가 그 사이에도 안내 조건이 생기지 않습니다.
                onDismiss: { if store.state.optionsTarget != nil { store.send(.card(.closeOptions)) } },
                onChoose: { card, option in store.send(.card(.choose(card, option))) }
            )
            // 열기와 목록 따라가기만 반영합니다. 닫기가 시작된 뒤의 목록 갱신으로 시트를 다시 띄우지 않습니다.
            .onChange(of: state.optionsTarget) { old, new in
                if old == nil || optionsTarget != nil { optionsTarget = new }
            }
            .manyakConfirmationAlert(
                shown?.title ?? "",
                isPresented: Binding(
                    get: { store.state.pendingDelete != nil },
                    set: { if !$0 { store.send(.card(.cancelDelete)) } }
                ),
                message: shown?.message,
                confirmLabel: shown?.confirmLabel ?? "",
                isDestructive: true
            ) {
                store.state.pendingDelete.map { store.send(.card(.confirmDelete($0))) }
            }
            .onChange(of: state.pendingDelete, initial: true) { _, card in
                if let card { confirmation = StudioDeleteConfirmation(card) }
            }
            .storyReportSheet(state.report) { store.send(.card(.report($0))) }
            .manyakOnExternalEntry {
                store.send(.card(.cancelDelete))
                store.send(.card(.report(.dismissForExternalEntry)))
            }
            #if DEBUG
                .modifier(StudioDebugOptions(store: store, optionsTarget: $optionsTarget))
            #endif
    }
}

#if DEBUG
    /// `-studioOptions <sheet|delete|deleting|report>`는 목록을 받은 뒤 `-studioOptionsCard <story|draft|pending|rejected>`
    /// (기본 story) 카드의 옵션 시트를 열거나 옵션 항목을 누른 뒤의 화면을 엽니다.
    /// `deleting`은 실제 삭제 요청을 보내므로 가짜 의존을 쓰는 `-debugPreview`에서만 받습니다.
    private struct StudioDebugOptions: ViewModifier {
        @MainActor private static var used = false

        let store: StudioStore
        @Binding var optionsTarget: StudioCard?

        func body(content: Content) -> some View {
            content.onChange(of: store.state.isListLoading) { _, loading in
                let defaults = UserDefaults.standard
                guard !loading, !Self.used, let mode = defaults.string(forKey: "studioOptions"),
                    let card = card(defaults.string(forKey: "studioOptionsCard") ?? "story")
                else { return }
                Self.used = true
                switch mode {
                case "sheet":
                    optionsTarget = card
                    store.send(.card(.openOptions(card)))
                case "delete": store.send(.card(.choose(card, .delete)))
                case "deleting" where defaults.string(forKey: "debugPreview") != nil:
                    store.send(.card(.confirmDelete(card)))
                case "report": store.send(.card(.choose(card, .report)))
                default: break
                }
            }
        }

        private func card(_ name: String) -> StudioCard? {
            let state = store.state
            return switch name {
            case "draft": state.drafts.first.map(StudioCard.draft)
            case "pending": state.submissions.first { $0.status == .pending }.map(StudioCard.submission)
            case "rejected": state.submissions.first { $0.status != .pending }.map(StudioCard.submission)
            default: state.stories.first.map(StudioCard.story)
            }
        }
    }
#endif

/// 새로고침 표시자는 이번 새로고침이 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: StudioStore) async {
    let completions = store.state.refreshCompletions
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.refreshCompletions > completions }) where done {
        return
    }
}
