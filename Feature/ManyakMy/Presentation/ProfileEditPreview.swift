#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakDesignSystem
    import SwiftUI

    /// 프로필 수정 확인용 화면입니다. 앱 셸과 라우터가 생기기 전까지 마이 자리의 단추에서 수정 화면을 쌓아 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 결과를 돌려줍니다. 실행 인자 `-profileEditScenario <이름>`으로 상태를 고릅니다.
    /// 이름은 `ProfileEditScenario`의 원시 값입니다. 가장자리 밀기와 화면 어디서나 미는 뒤로가기를 확인하려고
    /// 실제 내비게이션 스택에 쌓습니다. `-profileEditPresetSheet YES`면 연 뒤 프리셋 시트를 띄우고
    /// `-profileEditPresetPick <순번>`이면 그 칸을 고른 뒤 다시 엽니다. 프리셋은 서버처럼 40개이고
    /// `-previewLoadDelay`만큼 늦게 받습니다.
    public struct ProfileEditPreview: View {
        @State private var path: [Int] = []
        // 시트를 띄우려고 화면 밖에서 Store를 쥡니다. 시나리오는 쌓는 화면이 처음 만들어질 때 알아야 하므로 생성할 때 읽습니다.
        @State private var store = ProfileEditStore(
            source: PreviewEditSource(
                scenario: ProfileEditScenario(
                    rawValue: UserDefaults.standard.string(forKey: "profileEditScenario") ?? ""
                ) ?? .ready
            ),
            analytics: PreviewEditAnalytics()
        )

        public init() {}

        public var body: some View {
            NavigationStack(path: $path) {
                ManyakButton(MyText.profileEditTitle) { path.append(0) }
                    .navigationDestination(for: Int.self) { _ in
                        ProfileEditScreen(store: store, onClose: { path.removeAll() })
                    }
            }
            .task {
                if UserDefaults.standard.bool(forKey: "profileEditOpen") {
                    path = [0]
                }
                if UserDefaults.standard.bool(forKey: "profileEditPresetSheet") {
                    try? await Task.sleep(for: .seconds(1))
                    store.send(.openPresetSheet)
                    // `-profileEditPresetPick <순번>`이면 그 칸을 고르고, 고르면 닫히는 시트를 다시 열어 고른 표시를 보입니다.
                    let pick = UserDefaults.standard.integer(forKey: "profileEditPresetPick")
                    if pick > 0 {
                        // 프리셋은 `-previewLoadDelay`만큼 늦게 오므로 칸이 찰 때까지 기다립니다.
                        while !store.state.presets.indices.contains(pick - 1), !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(200))
                        }
                        try? await Task.sleep(for: .seconds(1))
                        let presets = store.state.presets
                        if presets.indices.contains(pick - 1) {
                            store.send(.selectPreset(presets[pick - 1]))
                            try? await Task.sleep(for: .seconds(1))
                            store.send(.openPresetSheet)
                        }
                    }
                }
            }
        }
    }

    enum ProfileEditScenario: String {
        /// 받아 둔 프로필로 바로 채웁니다. 저장은 1초 뒤 성공합니다.
        case ready
        /// 프로필을 받는 중입니다.
        case loading
        /// 프로필을 받지 못했습니다.
        case loadFailed
        /// 저장이 끝나지 않습니다. 저장 중 잠금과 뒤로 막음을 봅니다.
        case saving
        /// 저장이 409로 거절됩니다.
        case taken
        /// 프리셋 목록을 받지 못했습니다.
        case presetsFailed
    }

    @MainActor
    private final class PreviewEditSource: ProfileEditSource {
        private(set) var profile: MemberProfile?
        private let scenario: ProfileEditScenario

        init(scenario: ProfileEditScenario) {
            self.scenario = scenario
            if scenario != .loading, scenario != .loadFailed {
                profile = Self.sample
            }
        }

        static let sample = MemberProfile(
            id: "preview",
            nickname: "이야기꾼",
            profileImageURL: nil,
            profileThumbnail: nil,
            linkedProviders: [.google],
            creditBalance: 12_500,
            attendedToday: false
        )

        func refresh() async throws(CancellationError) -> DomainResult<MemberProfile> {
            if scenario == .loading {
                try? await Task.sleep(for: .seconds(3600))
            }
            try? await Task.sleep(for: .milliseconds(600))
            return .failure(.network)
        }

        func presets() async throws(CancellationError) -> DomainResult<[ProfilePreset]> {
            try? await Task.sleep(for: .milliseconds(400))
            try await debugPreviewLoadDelay()
            if scenario == .presetsFailed {
                return .failure(.network)
            }
            return .success(
                // 이미지는 그려지지 않지만 선택 판정은 주소로 하므로 서로 다른 주소를 둡니다.
                (1...40).map {
                    ProfilePreset(
                        key: "프리셋 \($0)",
                        imageURL: URL(string: "https://preview.invalid/\($0).png"),
                        thumbnail: nil
                    )
                }
            )
        }

        func saveProfile(
            nickname: String?,
            presetKey: String?
        ) async throws(CancellationError) -> DomainResult<MemberProfile> {
            switch scenario {
            case .saving:
                try? await Task.sleep(for: .seconds(3600))
                return .failure(.network)
            case .taken:
                try? await Task.sleep(for: .milliseconds(500))
                return .failure(.server(status: 409, code: "NICKNAME_TAKEN", requestId: nil))
            default:
                try? await Task.sleep(for: .seconds(1))
                return .success(Self.sample)
            }
        }
    }

    private struct PreviewEditAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
