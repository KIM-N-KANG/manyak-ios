#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import Observation
    import SwiftUI

    /// 추가 정보 단계 확인용 화면입니다. 서버와 이프 없이 단계의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-additionalInfoScenario`로 고릅니다.
    /// - `empty`(기본): 처음 들어온 상태. 빈 입력 한 행, 화풍 미선택, 공개.
    /// - `filled`: 추천 하나와 입력 세 행, 화풍과 비공개를 고른 상태.
    /// - `full`: 입력 열 행(추가 버튼 비활성).
    /// - `required`: 화풍 없이 완성을 눌러 안내가 보이는 상태.
    /// - `reselect`: 입력이 있는 채 다시 선택하기를 눌러 확인 알림창이 뜬 상태.
    /// - `artStylesLoading`, `artStylesFailed`: 화풍 목록을 받는 중, 받지 못함.
    /// - `restore`: 세션이 비어 기기 기록에서 채운 상태.
    /// - `submitting`, `submitFailed`: `filled`에서 완성을 눌러 요청을 남기는 중, 남기지 못해 안내가 보이는 상태.
    ///   요청은 남기거나 보내지 않습니다.
    /// - `shortage`, `shortageAttended`: `filled`에 정가보다 적은 잔액으로 완성을 눌러 이프 부족 시트가 열린 상태.
    ///   오늘 미출석과 출석 완료입니다. 비용은 늘 정가입니다.
    ///
    /// 보조: `-additionalInfoCost free|paid|unknown`(기본 free). `-draftSave saved|saving|conflict|failed`를 주면
    /// 1초 뒤 임시 저장을 눌러 그 결과를 보입니다. 이프 부족 시나리오에서는 대신 `-shortageAction charge|attendance`로
    /// 1초 뒤 시트의 버튼을 누르고, 충전 이동의 저장 결과를 `-draftSave`로 고릅니다. 출석 요청은 끝나지 않습니다.
    /// `-additionalInfoAddInputs <수>`를 주면 2초 뒤부터 2초마다 입력 행을 하나씩 더해 더한 행을 보이게 하는 스크롤을 녹화합니다.
    public struct AdditionalInfoPreview: View {
        private enum Scenario: String {
            case empty, filled, full, required, reselect, artStylesLoading, artStylesFailed, restore
            case submitting, submitFailed
            case shortage, shortageAttended

            var isShortage: Bool { self == .shortage || self == .shortageAttended }
        }

        @State private var store: AdditionalInfoStore
        private let scenario: Scenario

        public init() {
            let defaults = UserDefaults.standard
            let scenario =
                defaults.string(forKey: "additionalInfoScenario").flatMap(Scenario.init(rawValue:)) ?? .empty
            self.scenario = scenario
            let sessions = SimpleCreationSessions()
            sessions.open(draftId: PreviewData.draftId)
            let records = PreviewDraftRecords()
            records.holdsSubmission = scenario == .submitting
            let result = StorylineSessionResult(
                generation: PreviewData.generation,
                command: PreviewData.command,
                progress: Self.progress(for: scenario)
            )
            if scenario == .restore {
                records.record = .result(
                    result.generation,
                    command: result.command,
                    progress: result.progress,
                    serverDraftVersion: 0
                )
            } else {
                sessions.updateStorylines(result, draftId: PreviewData.draftId)
            }
            let cost = scenario.isShortage ? "paid" : defaults.string(forKey: "additionalInfoCost") ?? "free"
            _store = State(
                wrappedValue: AdditionalInfoStore(
                    draftId: PreviewData.draftId,
                    storylineIndex: 0,
                    records: records,
                    artStyles: PreviewArtStyles(
                        mode: scenario == .artStylesLoading ? .hold : scenario == .artStylesFailed ? .fail : .load
                    ),
                    sessions: sessions,
                    policy: PreviewPolicy(cost == "unknown" ? nil : PreviewData.policy),
                    trials: PreviewTrials(isFree: cost == "free"),
                    members: PreviewMemberCredit(
                        MemberCredit(balance: 300, attendedToday: scenario == .shortageAttended)
                    ),
                    attendance: PreviewAttendance(),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock(),
                    tutorial: PreviewTutorialProgress.fromArguments()
                )
            )
        }

        private static func progress(for scenario: Scenario) -> CreationProgress {
            switch scenario {
            case .filled, .submitting, .submitFailed, .shortage, .shortageAttended:
                CreationProgress(
                    selectedStorylineIndex: 0,
                    additionalInfoInputs: ["배경은 비 오는 서울로 해줘", "", "마지막은 열린 결말로 마무리해줘"],
                    selectedRecommendations: ["도윤의 과거를 더 자세히 그려줘"],
                    artStyle: "COMIC",
                    visibility: "PRIVATE"
                )
            case .full:
                CreationProgress(
                    selectedStorylineIndex: 0,
                    additionalInfoInputs: (1...10).map { "추가 정보 \($0)번째 줄" },
                    artStyle: "ANIME"
                )
            case .reselect:
                CreationProgress(selectedStorylineIndex: 0, additionalInfoInputs: ["배경은 비 오는 서울로 해줘"])
            default:
                CreationProgress(selectedStorylineIndex: 0)
            }
        }

        public var body: some View {
            NavigationStack {
                AdditionalInfoScreen(
                    store: store,
                    onReturnToStoryline: {},
                    onComplete: { _ in },
                    onOpenCreditCharge: {},
                    onClose: {}
                )
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .required, .submitting, .submitFailed, .shortage, .shortageAttended: store.send(.complete)
                case .reselect: store.send(.reselect)
                default: break
                }
                if scenario.isShortage {
                    try? await Task.sleep(for: .seconds(1))
                    switch UserDefaults.standard.string(forKey: "shortageAction") {
                    case "charge": store.send(.shortage(.charge))
                    case "attendance": store.send(.shortage(.claimAttendance))
                    default: break
                    }
                } else if UserDefaults.standard.string(forKey: "draftSave") != nil {
                    store.send(.saveDraft)
                }
                for _ in 0..<UserDefaults.standard.integer(forKey: "additionalInfoAddInputs") {
                    try? await Task.sleep(for: .seconds(2))
                    store.send(.addInput)
                }
                await sendPreviewCloseIfRequested { store.send(.close) }
            }
        }
    }

    private enum PreviewData {
        static let draftId = "preview-draft"
        static let command = StorylineGenerationCommand(
            requestId: "preview-request",
            genreTagIds: [1],
            protagonist: .init(name: "서린", gender: .female, featureTagIds: [101], customTags: []),
            supportingCharacters: []
        )
        static let generation = StorylineGeneration(
            simpleCreationId: 42,
            storylines: [
                .init(
                    id: 1,
                    storyline: "막차가 끊긴 밤, 서린은 아무도 없는 역에서 *낯선 안내 방송*을 듣는다. "
                        + "방송은 매일 밤 같은 시각, 존재하지 않는 **0호선**의 도착을 알린다. "
                        + "기억을 잃은 채 깨어난 서린은 열차에 오르는 사람들 사이에서 자신을 아는 듯한 남자, 도윤을 만난다.",
                    recommendedInfos: [
                        .init(id: 1, text: "도윤의 과거를 더 자세히 그려줘"),
                        .init(id: 2, text: "0호선의 비밀이 마지막에 밝혀지도록 해줘"),
                        .init(id: 3, text: "서린이 잃어버린 기억의 단서를 역 곳곳에 숨겨줘"),
                    ]
                )
            ]
        )
        static let artStyles: [ArtStyle] = [
            .init(code: "NONE", name: "없음", previewImageURL: nil),
            .init(code: "ANIME", name: "애니메이션", previewImageURL: url("ANIME")),
            .init(code: "SEMI_REAL", name: "반실사", previewImageURL: url("SEMI_REAL")),
            .init(code: "LIGHT_NOVEL", name: "라노벨", previewImageURL: url("LIGHT_NOVEL")),
            .init(code: "CINEMATIC", name: "시네마틱", previewImageURL: url("CINEMATIC")),
            .init(code: "COMIC", name: "코믹", previewImageURL: url("COMIC")),
        ]
        static let policy = CreditPolicy(
            signupReward: 3_000,
            inviteReward: 1_000,
            inviteMonthlyCap: 10,
            attendanceReward: 700,
            storyCreationCost: 1_500,
            chatImageCost: 0
        )

        static func url(_ code: String) -> URL? {
            URL(string: "https://cdn.manyak.app/art-styles/\(code).webp")
        }
    }

    private struct PreviewArtStyles: ArtStyleCatalogSource {
        enum Mode {
            case load, hold, fail
        }

        let mode: Mode

        func artStyles() async throws(CancellationError) -> DomainResult<[ArtStyle]> {
            switch mode {
            case .load: return .success(PreviewData.artStyles)
            case .fail: return .failure(.network)
            case .hold:
                do { try await Task.sleep(for: .seconds(600)) } catch { throw CancellationError() }
                return .failure(.network)
            }
        }
    }

    @MainActor
    @Observable
    private final class PreviewPolicy: CreditPolicyAccess {
        let policy: CreditPolicy?

        init(_ policy: CreditPolicy?) {
            self.policy = policy
        }
    }

    @MainActor
    @Observable
    private final class PreviewTrials: TrialsAccess {
        let trials: Trials?

        init(isFree: Bool) {
            let none = TrialUsage(used: 0, limit: 0)
            trials = Trials(
                chatTurn: none,
                chatImage: none,
                storyCreation: TrialUsage(used: isFree ? 0 : 1, limit: 1),
                storylineGeneration: none
            )
        }

        func refresh() async throws(CancellationError) {}
    }

    @MainActor
    @Observable
    private final class PreviewMemberCredit: MemberCreditAccess {
        let memberCredit: MemberCredit?

        init(_ memberCredit: MemberCredit) {
            self.memberCredit = memberCredit
        }

        func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
            memberCredit.map { .success($0) } ?? .failure(.network)
        }
    }

    /// 출석 요청 중 상태를 캡처할 수 있게 끝나지 않습니다. 실제 출석을 보내지 않습니다.
    private struct PreviewAttendance: AttendanceClaimer {
        func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult> {
            do { try await Task.sleep(for: .seconds(3600)) } catch { throw CancellationError() }
            return .failure(.network)
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
