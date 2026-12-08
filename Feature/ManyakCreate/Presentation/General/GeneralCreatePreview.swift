#if DEBUG
    import CoreGraphics
    import Foundation
    import ImageIO
    import ManyakCommon
    import SwiftUI
    import UniformTypeIdentifiers

    /// 일반 제작 폼 확인용 화면입니다. 서버 없이 폼의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    /// 등록, 업로드와 저장은 기기 안의 가짜 응답으로 끝나고 실제로 보내지 않습니다.
    ///
    /// `-generalScenario`로 고릅니다.
    /// - `profile`(기본): 새 제작의 빈 프로필 탭.
    /// - `errors`: 빈 폼에서 등록을 눌러 첫 오류 탭으로 옮긴 상태.
    /// - `settings`, `protagonist`, `supporting`, `start`, `events`, `publish`: 채운 초안을 이어서 연 그 탭.
    /// - `startErrors`: 두 번째 시작 상황에 오류가 있는 채 등록을 누른 상태.
    /// - `crop`: 표지 사진을 골라 자르기 시트가 열린 상태.
    /// - `uploaded`: 표지를 잘라 올린 상태.
    /// - `reviewing`, `uncertain`, `acceptanceFailed`: 등록 뒤 검토 중, 결과를 모름, 기기에 남기지 못함.
    /// - `loadFailed`: 이어서 열 초안을 읽지 못한 상태.
    /// - `resubmission`: 반려된 제출본을 연 상태. 칸 사유와 칸에 붙이지 못한 사유가 있습니다.
    /// - `resubmissionFailed`: 검토를 마치지 못한 제출본을 그 사유의 탭에서 연 상태.
    /// - `edit`, `editPending`, `editRejected`: 기존 스토리 수정, 수정 검토 중, 수정 반려.
    ///
    /// `-generalAddItems <수>`를 주면 `supporting`, `start`, `events`에서 2초마다 항목을 하나씩 더해
    /// 더한 항목을 보이게 하는 스크롤을 녹화합니다.
    public struct GeneralCreatePreview: View {
        private enum Scenario: String {
            case profile, errors, settings, protagonist, supporting, start, events, publish, startErrors
            case crop, uploaded, reviewing, uncertain, acceptanceFailed, loadFailed
            case resubmission, resubmissionFailed, edit, editPending, editRejected
        }

        @State private var store: GeneralCreateStore
        /// `-generalPushed YES`면 빈 화면 위에 쌓아 열고 닫으면 빼서, 뒤로 버튼과 가장자리 밀기 전환을 녹화합니다.
        @State private var isOpen = true
        private let isPushed = UserDefaults.standard.bool(forKey: "generalPushed")
        private let scenario: Scenario

        public init() {
            let scenario =
                UserDefaults.standard.string(forKey: "generalScenario").flatMap(Scenario.init(rawValue:)) ?? .profile
            self.scenario = scenario
            let resume = ![.profile, .errors, .crop, .uploaded].contains(scenario)
            let records = PreviewGeneralRecords(recordsAcceptance: scenario != .acceptanceFailed)
            let entry: GeneralFormEntry =
                switch scenario {
                case .resubmission, .resubmissionFailed: .resubmission(submissionId: "preview-submission")
                case .edit, .editPending, .editRejected: .edit(storyId: "preview-story")
                default: .create(draftId: "preview-general-draft", resume: resume)
                }
            let review: GeneralReview? =
                switch scenario {
                case .resubmission, .editRejected: Self.rejectedReview
                case .resubmissionFailed:
                    GeneralReview(
                        submissionId: "preview-submission",
                        status: .failed,
                        issues: [GeneralReview.Issue(path: "startSettings[0].prologue", reason: "")],
                        imageErrors: [
                            GeneralReview.ImageError(
                                path: "characters[0].images[0].objectKey",
                                errorCode: "IMAGE_INVALID"
                            )
                        ]
                    )
                case .editPending: GeneralReview(submissionId: "preview-submission", status: .pending)
                default: nil
                }
            _store = State(
                wrappedValue: GeneralCreateStore(
                    entry: entry,
                    drafts: PreviewGeneralDrafts(
                        form: scenario == .startErrors ? Self.startErrorForm : Self.sampleForm,
                        fails: scenario == .loadFailed
                    ),
                    stories: PreviewGeneralStories(
                        registers: scenario != .uncertain,
                        content: Self.sampleContent,
                        review: review
                    ),
                    records: records,
                    catalog: PreviewKeywordCatalog(),
                    analytics: PreviewKeywordAnalytics(),
                    clock: SystemPreviewClock()
                )
            )
        }

        public var body: some View {
            NavigationStack {
                if isPushed {
                    Color.clear.navigationDestination(isPresented: $isOpen) {
                        GeneralCreateScreen(store: store) { isOpen = false }
                    }
                } else {
                    GeneralCreateScreen(store: store, onClose: {})
                }
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .profile, .loadFailed, .resubmission, .resubmissionFailed, .edit, .editPending, .editRejected:
                    break
                case .errors, .startErrors:
                    store.send(.submit)
                case .settings: store.send(.selectTab(.settings))
                case .protagonist: store.send(.selectTab(.protagonist))
                case .supporting: store.send(.selectTab(.supporting))
                case .start: store.send(.selectTab(.start))
                case .events: store.send(.selectTab(.events))
                case .publish: store.send(.selectTab(.publish))
                case .crop:
                    store.send(.pickImage(.cover) { Self.sampleImage })
                case .uploaded:
                    store.send(.pickImage(.cover) { Self.sampleImage })
                    try? await Task.sleep(for: .seconds(1))
                    store.send(.applyCrop(CGRect(x: 0, y: 0, width: 600, height: 800)))
                case .reviewing, .uncertain, .acceptanceFailed:
                    store.send(.selectTab(.publish))
                    store.send(.submit)
                }
                for _ in 0..<UserDefaults.standard.integer(forKey: "generalAddItems") {
                    try? await Task.sleep(for: .seconds(2))
                    if let intent = Self.addIntent(for: scenario) { store.send(intent) }
                }
                await sendPreviewCloseIfRequested { store.send(.close) }
            }
        }

        private static func addIntent(for scenario: Scenario) -> GeneralCreateIntent? {
            switch scenario {
            case .supporting: .addSupporting
            case .start: .addStart
            case .events: .addEvent
            default: nil
            }
        }

        private nonisolated static var sampleImage: Data? {
            let width = 1200
            let height = 900
            guard
                let context = CGContext(
                    data: nil,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                ),
                let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [
                        CGColor(red: 0.2, green: 0.3, blue: 0.6, alpha: 1),
                        CGColor(red: 0.9, green: 0.6, blue: 0.3, alpha: 1),
                    ]
                        as CFArray,
                    locations: [0, 1]
                )
            else { return nil }
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
            guard let image = context.makeImage() else { return nil }
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
            return data as Data
        }

        private static var sampleForm: GeneralStoryForm {
            var form = GeneralStoryForm()
            form.title = "노선도에 없는 역"
            form.oneLineIntro = "막차에서 내린 곳은 존재하지 않는 역이었다."
            form.world = "유실역은 막차가 끊긴 뒤에만 불이 켜지는, 노선도에 없는 역이다."
            form.progression = "역무실, 보관소, 개찰구 순서로 한 곳씩 탐색하며 단서를 모은다."
            form.descriptionRatio = 6
            form.protagonist.name = "윤해솔"
            form.protagonist.gender = .female
            form.protagonist.feature = "막차에서 잘못 내려 유실역에 남겨진 회사원이다."
            form.supporting[0].name = "도하람"
            form.supporting[0].gender = .male
            form.supporting[0].description = "유실물 보관소를 지키는 무뚝뚝한 관리인"
            var second = GeneralCharacter()
            second.name = "서은결"
            second.gender = .female
            form.supporting.append(second)
            form.startSettings[0].name = "불 꺼진 승강장"
            form.startSettings[0].prologue = "막차 문이 닫히는 소리에 {username}은(는) 잠에서 깼다."
            form.startSettings[0].situation = "텅 빈 승강장 끝, 유실물 보관소 창구에만 불이 켜져 있다."
            form.startSettings[0].suggestedInputs = ["창구로 다가간다", "출구 계단을 찾는다", "휴대전화를 확인한다"]
            var ending = GeneralEnding()
            ending.name = "첫차"
            ending.minTurns = "20"
            ending.condition = "보관소에서 동생의 기억을 되찾고 첫차에 오른다."
            ending.epilogue = "새벽빛이 드는 첫차 안에서 잔잔하게 마무리한다."
            form.startSettings[0].endings = [ending]
            var event = GeneralMainEvent()
            event.name = "도하람의 장부"
            event.description = "보관소 장부에는 맡겨진 물건과 기억의 주인이 모두 적혀 있다."
            event.keySentence = "{username}이(가) 장부를 보여 달라고 한다."
            form.mainEvents = [event]
            form.description = "막차에서 잘못 내린 주인공은 노선도에 없는 유실역에 홀로 남는다."
            form.genres = ["괴담"]
            return form
        }

        /// 반려 사유입니다. 제목 칸, 첫 주변 인물 이미지, 칸에 붙이지 못한 주인공 설정 사유를 둡니다.
        private static var rejectedReview: GeneralReview {
            GeneralReview(
                submissionId: "preview-submission",
                status: .rejected,
                issues: [
                    GeneralReview.Issue(path: "title", reason: "실존 인물을 떠올리게 하는 제목이에요."),
                    GeneralReview.Issue(path: "storySettings.userRoleSetting", reason: "주인공 설정에 폭력적인 표현이 있어요."),
                ]
            )
        }

        /// 서버가 돌려주는 모양으로 바꾼 예시 입력입니다.
        private static var sampleContent: GeneralStoryContent {
            let form = sampleForm
            let request = GeneralStoryRequest(form: form, draftId: nil)
            var content = GeneralStoryContent()
            content.title = request.title
            content.oneLineIntro = request.oneLineIntro
            content.description = request.description
            content.genres = request.genres
            content.protagonistName = request.protagonistName
            content.storySettings = GeneralStoryContent.Settings(
                worldSetting: request.storySettings.worldSetting,
                characterSetting: request.storySettings.characterSetting,
                userRoleSetting: request.storySettings.userRoleSetting,
                ruleSetting: request.storySettings.ruleSetting
            )
            content.startSettings = request.startSettings.enumerated().map { index, start in
                GeneralStoryContent.Start(
                    id: "start-\(index)",
                    name: start.name,
                    prologue: start.prologue,
                    startSituation: start.startSituation,
                    suggestedInputs: start.suggestedInputs,
                    endings: (start.endings ?? []).map {
                        GeneralStoryContent.Ending(
                            name: $0.name,
                            minTurns: $0.requirement.minTurns,
                            achievementCondition: $0.requirement.achievementCondition,
                            epilogue: $0.epilogue
                        )
                    }
                )
            }
            content.mainEvents = request.mainEvents.map {
                GeneralStoryContent.Event(name: $0.name, description: $0.description, keySentence: $0.keySentence)
            }
            content.characters = request.characters.enumerated().map { index, character in
                GeneralStoryContent.Character(
                    id: "character-\(index)",
                    name: character.name,
                    description: character.description
                )
            }
            return content
        }

        private static var startErrorForm: GeneralStoryForm {
            var form = sampleForm
            var start = GeneralStartSetting()
            start.name = "닫힌 개찰구"
            form.startSettings.append(start)
            return form
        }
    }

    private struct PreviewGeneralDrafts: GeneralDraftRequests {
        let form: GeneralStoryForm
        let fails: Bool

        func generalDraft(id: String) async throws(CancellationError) -> DomainResult<GeneralDraftDetail> {
            if fails { return .failure(.network) }
            return .success(
                GeneralDraftDetail(
                    version: 1,
                    payload: GeneralDraftPayload(json: GeneralDraftPayload.json(form), imageURLs: [:])
                )
            )
        }

        func saveGeneralDraft(
            id: String,
            body: GeneralDraftSaveBody
        ) async throws(CancellationError) -> DomainResult<Int64> {
            .success((body.baseVersion ?? 0) + 1)
        }
    }

    private struct PreviewGeneralStories: GeneralStoryRequests {
        let registers: Bool
        let content: GeneralStoryContent
        let review: GeneralReview?

        func presign(
            kind: GeneralImageKind,
            contentLength: Int,
            storyId: String?
        ) async throws(CancellationError) -> DomainResult<ImagePresign> {
            .success(ImagePresign(uploadUrl: "https://example.invalid/upload", objectKey: "preview/cover.jpg"))
        }

        func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
            registers ? .success("preview-submission") : .failure(.network)
        }

        /// 결과는 내지 않고 검토 중으로 둡니다. 미리보기에서 승인이나 반려로 화면을 옮기지 않습니다.
        func submission(id: String) async throws(CancellationError) -> DomainResult<GeneralSubmission> {
            .success(
                GeneralSubmission(
                    review: review ?? GeneralReview(submissionId: id, status: .pending),
                    storyId: nil,
                    content: content
                )
            )
        }

        func resubmit(id: String, request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String>
        {
            .success(id)
        }

        func editForm(storyId: String) async throws(CancellationError) -> DomainResult<GeneralEditForm> {
            .success(GeneralEditForm(content: content, review: review))
        }

        func update(
            storyId: String,
            patch: GeneralStoryPatch
        ) async throws(CancellationError) -> DomainResult<GeneralUpdateResult> {
            .success(.accepted(submissionId: "preview-submission"))
        }

        func deleteCover(storyId: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }
    }

    @MainActor
    private final class PreviewGeneralRecords: GeneralCreationRecords {
        let recordsAcceptance: Bool
        let memberId: String? = "preview-member"

        init(recordsAcceptance: Bool) {
            self.recordsAcceptance = recordsAcceptance
        }

        func isGeneralDraftAccepted(_ draftId: String) async -> Bool? { false }

        func recordGeneralAcceptance(draftId: String, submissionId: String, ownerId: String) async -> Bool {
            recordsAcceptance
        }

        func notifySubmissionChanged() {}
    }
#endif
