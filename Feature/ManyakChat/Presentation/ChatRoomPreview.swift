#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakReport
    import SwiftUI
    import Synchronization

    /// 채팅방 확인용 화면입니다. 서버 없이 메시지가 여러 개인 방을 열어 스크롤과 앵커를 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-chatPreviewTurns <개수>`로 턴 수(기본 6, 0이면 프롤로그만)를 고릅니다. 방의 `-debugChatSend "<입력>"`으로 보내면
    /// 응답 조각을 `-chatPreviewTokens <개수>`개(기본 60) 0.15초 간격으로 흘린 뒤 확정합니다.
    /// `-chatPreviewGenerating <continue|regenerate|edit>`는 서버가 응답을 만들고 있는 방에 들어와 이어받는 경우입니다.
    /// 입력 수정은 첫 턴을 고친 생성입니다.
    /// 재생성은 마지막 턴의 응답을 새로 만듭니다. `-chatPreviewFails YES`면 조각을 다 흘린 뒤 확정하지 않고 실패합니다.
    /// `-chatPreviewEndingTurn <순번>`은 그 턴(1부터)을 엔딩 도달 턴으로 만듭니다. 마지막 턴이면 다시 생성 버튼이 없습니다.
    /// 회원 잔액은 `-chatPreviewBalance <잔액>`(기본 1200)이고 오늘 출석하지 않은 회원입니다. 메뉴의 서버 요청은 끝나지 않습니다.
    /// 모델은 라이트 20(할인 `-chatPreviewPromotion <가격>`), 오로라 50이고 이미지 비용은 10입니다. 체험은 턴 3회 가운데
    /// `-chatPreviewTrialsUsed <횟수>`(기본 3, 다 씀)를 썼고 이미지 체험은 다 썼습니다. `-chatPreviewSettingsFails YES`면 응답 설정 저장이
    /// 1초 뒤 실패합니다. 기기 누적 이어쓰기는 1회에서 시작해 `-debugChatSend`로 한 번 보내면 실시간 이미지 안내가 열립니다.
    /// `-chatPreviewImages YES`면 프롤로그에 장면 이미지, 마지막 턴에 인물 이미지를 두고 응답 조각 세 번째 뒤에 인물 이미지가
    /// 도착합니다. `-debugChatImageViewer <scene|character|streamed>`는 그 그림의 뷰어를 누르기 없이 엽니다(`streamed`는
    /// 진행 조각의 이미지가 도착한 뒤). 누른 자리가 없어 시스템 기본 확대로 열립니다. `-debugChatViewerThenMenu <밀리초>`는
    /// 처음 열린 뷰어를 닫고 그 밀리초 뒤 더보기를 엽니다.
    /// 방 제목은 `-chatPreviewTitle "<제목>"`으로 바꿔 긴 제목의 말줄임을 캡처합니다.
    /// 첫 채팅 투어는 `-chatPreviewTurns 0 -chatPreviewTour YES`, 스텝은 `-debugChatTourStep <순번>`, 추천 안내는
    /// `-chatPreviewTurns 0 -chatPreviewHint YES`로 엽니다.
    /// 입력 영역은 `-chatPreviewBlocks`, `-chatPreviewGrowBlocks`(아래 설명)와 `-debugChatFocus YES`(첫 입력칸에 초점, 키보드)로 캡처합니다.
    /// 첫 칸을 여러 줄로 채우려면 `-chatPreviewBlockLines <줄 수>`, 입력 영역이 내려가고 올라오는 전환은 `-chatPreviewEditCycle`(아래 설명)을 씁니다.
    public struct ChatRoomPreview: View {
        @State private var store: ChatRoomStore

        private let embedsNavigationStack: Bool

        /// 다른 미리보기의 스택에 쌓을 때는 `embedsNavigationStack`을 끕니다.
        public init(embedsNavigationStack: Bool = true) {
            self.embedsNavigationStack = embedsNavigationStack
            let defaults = UserDefaults.standard
            let turns =
                defaults.object(forKey: "chatPreviewTurns") == nil ? 6 : defaults.integer(forKey: "chatPreviewTurns")
            let tokens =
                defaults.object(forKey: "chatPreviewTokens") == nil ? 60 : defaults.integer(forKey: "chatPreviewTokens")
            let room = PreviewRoom(
                turns: turns,
                generating: defaults.string(forKey: "chatPreviewGenerating"),
                endingTurn: defaults.integer(forKey: "chatPreviewEndingTurn"),
                images: defaults.bool(forKey: "chatPreviewImages")
            )
            _store = State(
                wrappedValue: ChatRoomStore(
                    chatId: PreviewRoom.chatId,
                    details: room,
                    models: room,
                    streams: PreviewStreams(
                        room: room,
                        tokens: tokens,
                        fails: defaults.bool(forKey: "chatPreviewFails"),
                        images: defaults.bool(forKey: "chatPreviewImages")
                    ),
                    choices: room,
                    preferences: PreviewPreferences(),
                    trials: PreviewCreditData(),
                    credits: PreviewCredit(
                        MemberCredit(
                            balance: defaults.object(forKey: "chatPreviewBalance") == nil
                                ? 1200 : defaults.integer(forKey: "chatPreviewBalance"),
                            attendedToday: false
                        )
                    ),
                    policies: PreviewCreditData(),
                    menu: ChatRoomMenuServices(
                        actions: PreviewMenu(forkFails: defaults.bool(forKey: "chatPreviewFails")),
                        starter: PreviewMenu(),
                        attendance: PreviewMenu(),
                        transactions: PreviewMenu(),
                        reports: StoryReportSubmitter(
                            reports: PreviewMenu(),
                            analytics: PreviewAnalytics(),
                            crashes: PreviewAnalytics(),
                            showToast: { _ in }
                        ),
                        webURL: URL(string: "https://manyak.app")
                    ),
                    analytics: PreviewAnalytics(),
                    clock: SystemClock()
                )
            )
        }

        public var body: some View {
            Group {
                if embedsNavigationStack {
                    NavigationStack { room }
                } else {
                    room
                }
            }
            .task { await openViewerIfRequested() }
            .task { await fillBlocksIfRequested() }
            .task { await openMenuAfterViewerIfRequested() }
            .task { try? await cycleEditorIfRequested() }
        }

        /// `-chatPreviewEditCycle <cancel|confirm>`은 방을 연 3초 뒤부터 2초 간격으로 끝에서 두 번째 턴의 입력 수정을 열고
        /// 닫기를 두 번 해 입력 영역이 내려가고 올라오는 모습을 녹화합니다. cancel은 취소로 닫고, confirm은 고친 입력을 보내
        /// 생성 중에 입력 영역이 다시 올라오게 합니다(`-chatPreviewFails YES`면 실패 뒤 편집기가 돌아와 다시 내려갑니다).
        private func cycleEditorIfRequested() async throws {
            guard let mode = UserDefaults.standard.string(forKey: "chatPreviewEditCycle") else { return }
            while store.state.detail == nil { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: .seconds(3))
            for _ in 0..<2 {
                guard let turns = store.state.detail?.turns, turns.count >= 2 else { return }
                let turnId = turns[turns.count - 2].id
                store.send(.turn(.edit(turnId: turnId)))
                try await Task.sleep(for: .seconds(2))
                if mode == "confirm" {
                    let edited = "고친 입력"
                    store.send(.turn(.editDraft(turnId: turnId, text: edited)))
                    store.send(.turn(.submitEdit))
                    store.send(.turn(.confirm(.edit(turnId: turnId, userInput: edited, laterTurnCount: 1))))
                    try await Task.sleep(for: .seconds(15))
                } else {
                    store.send(.turn(.cancelEdit))
                    try await Task.sleep(for: .seconds(2))
                }
            }
        }

        private var room: some View {
            ChatRoomScreen(store: store) { _ in }
                // 앱에서는 라우트 화면이 붙이는 왼쪽 제목을 미리보기에도 붙입니다.
                .toolbarRole(.editor)
        }

        /// `-chatPreviewBlocks <개수>`는 방이 열리면 블럭 입력을 그 개수까지 상황과 대사를 번갈아 늘립니다.
        /// `-chatPreviewGrowBlocks <개수>`는 그 뒤 2초를 기다렸다가 칸을 더 늘려 입력 영역이 자랄 때의 대화 위치를 캡처합니다.
        private func fillBlocksIfRequested() async {
            let defaults = UserDefaults.standard
            let target = defaults.integer(forKey: "chatPreviewBlocks")
            let grow = defaults.integer(forKey: "chatPreviewGrowBlocks")
            guard target > 0 || grow > 0 else { return }
            while store.state.detail == nil {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            func add(_ count: Int) {
                for index in 0..<max(0, count) {
                    store.send(.composer(.addBlock(index.isMultiple(of: 2) ? .situation : .dialogue)))
                }
            }
            add(target - store.state.composer.blocks.count)
            guard grow > 0 else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            add(grow)
        }

        private func openViewerIfRequested() async {
            guard let target = UserDefaults.standard.string(forKey: "debugChatImageViewer") else { return }
            let marker: (String, Bool)? =
                switch target {
                case "scene": (PreviewRoom.sceneImage, false)
                case "character": (PreviewRoom.characterImage, true)
                case "streamed": (PreviewRoom.streamedImage, true)
                default: nil
                }
            guard let (string, isCharacter) = marker, let url = URL(string: string) else { return }
            while !store.state.showsImage(url) {
                do {
                    try await Task.sleep(for: .milliseconds(100))
                } catch {
                    return
                }
            }
            store.send(.openImage(url, isCharacter: isCharacter))
        }

        /// `-debugChatViewerThenMenu <밀리초>`는 처음 뷰어가 열리면(누르기나 `-debugChatImageViewer`) 1.5초 뒤 닫고 그 밀리초
        /// 뒤 더보기를 열어 뷰어가 닫힌 직후 뜨는 시트를 녹화합니다. 한 번만 동작합니다.
        private func openMenuAfterViewerIfRequested() async {
            guard let millis = UserDefaults.standard.string(forKey: "debugChatViewerThenMenu").flatMap(Int.init) else {
                return
            }
            do {
                while store.state.imageViewerURL == nil { try await Task.sleep(for: .milliseconds(50)) }
                try await Task.sleep(for: .milliseconds(1500))
                store.send(.closeImageViewer)
                try await Task.sleep(for: .milliseconds(millis))
            } catch {
                return
            }
            store.send(.menu(.open))
        }
    }

    /// 방의 확정 상세입니다. 응답을 확정하면 턴을 하나 더합니다.
    private final class PreviewRoom: ChatDetailSource, ChatChoicesGenerating, ChatModelSource {
        static let chatId = "preview"
        private static let storyImages =
            "https://dev-cdn.manyak.app/characters/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/"
        static let sceneImage =
            "https://dev-cdn.manyak.app/scenes/originals/cca6358a-0ef3-4709-88d1-100b9faeeca8/"
            + "01-프롤로그1-막차의빈자리_378b6ed5.webp"
        static let characterImage = storyImages + "서지안_3ec18b5c.webp"
        static let streamedImage = storyImages + "차민재_22758acf.webp"
        private static let reply =
            "검사장은 한순간 숨소리조차 사라진 듯 *조용해졌다.* 서린은 천천히 고개를 들어 문 쪽을 바라보았다. "
            + "**\"누가 왔어?\"** 낮게 깔린 목소리가 복도 끝까지 번졌다. "

        private let turns: Mutex<[ChatTurn]>
        private let generating: Mutex<GeneratingTurn?>
        private let images: Bool

        init(turns count: Int, generating kind: String?, endingTurn: Int, images: Bool) {
            self.images = images
            let last = count > 0 ? Int64(count) : nil
            let resumed: GeneratingTurn? =
                switch kind {
                case "continue":
                    GeneratingTurn(kind: .continue, userInput: "들어오기 전에 보낸 입력", targetTurnId: nil, generationId: "g")
                case "regenerate":
                    GeneratingTurn(kind: .regenerate, userInput: nil, targetTurnId: last, generationId: "g")
                case "edit":
                    GeneratingTurn(
                        kind: .edit,
                        userInput: "고친 입력. 문을 천천히 연다",
                        targetTurnId: last == nil ? nil : 1,
                        generationId: "g"
                    )
                default: nil
                }
            generating = Mutex(resumed)
            turns = Mutex(
                (0..<max(0, count)).map { index in
                    ChatTurn(
                        id: Int64(index + 1),
                        userInput: "\(index + 1)번째 입력. 조심스럽게 주변을 둘러본다",
                        aiOutput: (images && index + 1 == count
                            ? "[[\(Self.characterImage)]]\n\n서지안: \"왔어?\"\n\n" : "")
                            + String(repeating: Self.reply, count: 3),
                        choices: ["문을 연다", "숨을 죽인다", "서린을 부른다"],
                        reachedEnding: index + 1 == endingTurn ? "다시 열린 0호선" : nil
                    )
                }
            )
        }

        func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
            // `-chatPreviewLoadDelay <밀리초>`는 상세 응답을 늦춰 진입 전환과 불러오기 골격을 캡처합니다.
            let delay = UserDefaults.standard.integer(forKey: "chatPreviewLoadDelay")
            if delay > 0 {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { throw CancellationError() }
            }
            return .success(
                ChatDetail(
                    id: Self.chatId,
                    storyId: "preview-story",
                    storyTitle: UserDefaults.standard.string(forKey: "chatPreviewTitle") ?? "0호선",
                    prologue: (images ? "[[\(Self.sceneImage)]]\n\n" : "") + String(repeating: Self.reply, count: 2),
                    turns: turns.withLock { $0 },
                    suggestedInputs: ["문을 연다", "숨을 죽인다"],
                    generatingTurn: generating.withLock { $0 },
                    model: "LITE",
                    longResponse: false
                )
            )
        }

        func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]> {
            let defaults = UserDefaults.standard
            let promotion =
                defaults.object(forKey: "chatPreviewPromotion") == nil
                ? nil : defaults.integer(forKey: "chatPreviewPromotion")
            return .success([
                ChatModel(code: "LITE", name: "라이트", turnCost: 20, promotionTurnCost: promotion),
                ChatModel(code: "AURORA", name: "오로라", turnCost: 50),
            ])
        }

        func changeSettings(
            chatId: String,
            _ change: ChatSettingsChange
        ) async throws(CancellationError)
            -> DomainResult<Void>
        {
            guard UserDefaults.standard.bool(forKey: "chatPreviewSettingsFails") else { return .success(()) }
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                throw CancellationError()
            }
            return .failure(.unknown)
        }

        /// 이어받던 생성을 확정합니다. 재생성은 대상 턴의 응답을 바꾸고 이어쓰기는 턴을 하나 더합니다.
        func confirmResumed(aiOutput: String) {
            guard
                let resumed = generating.withLock({ value in
                    defer { value = nil }
                    return value
                })
            else { return }
            if resumed.kind == .regenerate, let target = resumed.targetTurnId {
                replace(turnId: target, aiOutput: aiOutput)
            } else if resumed.kind == .edit, let target = resumed.targetTurnId {
                edit(turnId: target, userInput: resumed.userInput ?? "", aiOutput: aiOutput)
            } else {
                confirm(userInput: resumed.userInput ?? "", aiOutput: aiOutput)
            }
        }

        /// 재생성을 확정합니다. 사용자 입력은 두고 응답만 바꿉니다.
        func replace(turnId: Int64, aiOutput: String) {
            turns.withLock { turns in
                guard let index = turns.firstIndex(where: { $0.id == turnId }) else { return }
                let old = turns[index]
                turns[index] = ChatTurn(
                    id: old.id,
                    userInput: old.userInput,
                    aiOutput: aiOutput,
                    choices: old.choices,
                    reachedEnding: nil
                )
            }
        }

        /// 입력 수정을 확정합니다. 고친 턴부터 지우고 새 ID의 턴 하나를 둡니다.
        func edit(turnId: Int64, userInput: String, aiOutput: String) {
            turns.withLock { turns in
                guard let index = turns.firstIndex(where: { $0.id == turnId }) else { return }
                let nextId = (turns.map(\.id).max() ?? 0) + 1
                turns.removeSubrange(index...)
                turns.append(
                    ChatTurn(
                        id: nextId,
                        userInput: userInput,
                        aiOutput: aiOutput,
                        choices: ["문을 연다", "숨을 죽인다", "서린을 부른다"],
                        reachedEnding: nil
                    )
                )
            }
        }

        func confirm(userInput: String, aiOutput: String) {
            turns.withLock { turns in
                turns.append(
                    ChatTurn(
                        id: Int64(turns.count + 1),
                        userInput: userInput,
                        aiOutput: aiOutput,
                        choices: ["문을 연다", "숨을 죽인다", "서린을 부른다"],
                        reachedEnding: nil
                    )
                )
            }
        }
    }

    /// 보낸 입력에 정한 응답을 조각으로 나눠 흘립니다.
    private struct PreviewStreams: ChatGenerationStreaming {
        let room: PreviewRoom
        let tokens: Int
        let fails: Bool
        let images: Bool

        func stream(
            chatId: String,
            _ request: ChatStreamRequest,
            onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
        ) async throws(CancellationError) -> ChatStreamEnd {
            let userInput: String?
            var regenerating: Int64?
            var editing: Int64?
            switch request {
            case .continue(let input, _, _, _): userInput = input
            case .reconnect: userInput = nil
            case .regenerate(let turnId, _): (userInput, regenerating) = (nil, turnId)
            case .edit(let turnId, let input, _): (userInput, editing) = (input, turnId)
            }
            await onEvent(.started(generationId: "preview"))
            let pieces = (0..<max(1, tokens)).map { index in
                (index == 0 ? "" : index.isMultiple(of: 5) ? "\n\n" : " ") + "어둠 속에서 무언가 움직였다."
            }
            // 이미지는 `-chatPreviewImageAfter`번째(기본 3) 조각 뒤에 도착하고, 확정 본문에는 같은 자리에 저장 마커로
            // 남습니다. 진행 조각은 서버처럼 마커 줄만 이미지 이벤트로 바뀌어 앞뒤 빈 줄과 이름 라벨이 글자 조각으로 옵니다.
            let defaults = UserDefaults.standard
            let after =
                defaults.object(forKey: "chatPreviewImageAfter") == nil
                ? 3 : max(0, defaults.integer(forKey: "chatPreviewImageAfter"))
            let imageAfter = images && pieces.count > after ? after : nil
            // `-chatPreviewFirstTokenDelay <밀리초>`는 첫 조각 전 대기 모양을 그만큼 보입니다.
            let firstDelay = defaults.integer(forKey: "chatPreviewFirstTokenDelay")
            func wait(_ milliseconds: Int) async throws(CancellationError) {
                do {
                    try await Task.sleep(for: .milliseconds(milliseconds))
                } catch {
                    throw CancellationError()
                }
            }
            for (index, piece) in pieces.enumerated() {
                try await wait(index == 0 ? max(150, firstDelay) : 150)
                if index == imageAfter {
                    if index > 0 { await onEvent(.token("\n\n")) }
                    await onEvent(.characterImage(name: "차민재", url: PreviewRoom.streamedImage))
                    try await wait(150)
                    await onEvent(.token("\n\n차민재: " + piece.trimmingCharacters(in: .whitespacesAndNewlines)))
                } else {
                    await onEvent(.token(piece))
                }
            }
            if fails { return .failed }
            var output = pieces.joined()
            if let imageAfter {
                let head = pieces.prefix(imageAfter).joined()
                let tail = pieces.dropFirst(imageAfter).joined().trimmingCharacters(in: .whitespacesAndNewlines)
                output = (head.isEmpty ? "" : head + "\n\n") + "[[\(PreviewRoom.streamedImage)]]\n\n차민재: " + tail
            }
            if let regenerating {
                room.replace(turnId: regenerating, aiOutput: output)
            } else if let editing, let userInput {
                room.edit(turnId: editing, userInput: userInput, aiOutput: output)
            } else if let userInput {
                room.confirm(userInput: userInput, aiOutput: output)
            } else {
                room.confirmResumed(aiOutput: output)
            }
            return .completed
        }
    }

    private final class PreviewPreferences: ChatDevicePreferences {
        /// 실행 인자 `-chat_input_mode PLAIN`이면 일반 입력으로 엽니다.
        var inputMode: ChatInputMode {
            UserDefaults.standard.string(forKey: "chat_input_mode") == "PLAIN" ? .plain : .block
        }
        func setInputMode(_ mode: ChatInputMode) {}
        var choicesEnabled: Bool { true }
        func setChoicesEnabled(_ enabled: Bool) {}
        /// `-chatPreviewRealtimeImage YES`면 실시간 이미지를 켠 기기로 엽니다. 응답 대기가 4:3 장면 자리 모양입니다.
        var realtimeImageEnabled: Bool { UserDefaults.standard.bool(forKey: "chatPreviewRealtimeImage") }
        func setRealtimeImageEnabled(_ enabled: Bool) {}
        private let completedTurns = Mutex(1)
        func recordCompletedTurn() -> Int? {
            completedTurns.withLock { count in
                count = min(count + 1, 3)
                return count
            }
        }
        /// 투어와 추천 안내 기록은 메모리에만 두어 기기의 실제 기록을 바꾸지 않습니다. `-chatPreviewTour YES`면 투어를,
        /// `-chatPreviewHint YES`면 추천 안내를 아직 보지 않은 기기로 엽니다.
        private let seen = Mutex(
            (
                tour: !UserDefaults.standard.bool(forKey: "chatPreviewTour"),
                hint: !UserDefaults.standard.bool(forKey: "chatPreviewHint")
            )
        )
        var tourSeen: Bool { seen.withLock { $0.tour } }
        func markTourSeen() { seen.withLock { $0.tour = true } }
        var choicesHintSeen: Bool { seen.withLock { $0.hint } }
        func markChoicesHintSeen() { seen.withLock { $0.hint = true } }
    }

    @Observable
    private final class PreviewCreditData: TrialsAccess, CreditPolicyAccess {
        var trials: Trials? = {
            let defaults = UserDefaults.standard
            let used =
                defaults.object(forKey: "chatPreviewTrialsUsed") == nil
                ? 3 : defaults.integer(forKey: "chatPreviewTrialsUsed")
            return Trials(
                chatTurn: TrialUsage(used: used, limit: 3),
                chatImage: TrialUsage(used: 3, limit: 3),
                storyCreation: TrialUsage(used: 1, limit: 1),
                storylineGeneration: TrialUsage(used: 1, limit: 1)
            )
        }()
        var policy: CreditPolicy? = CreditPolicy(
            signupReward: 1000,
            inviteReward: 100,
            inviteMonthlyCap: 5,
            attendanceReward: 100,
            storyCreationCost: 250,
            chatImageCost: 10
        )

        func refresh() async throws(CancellationError) {}
    }

    private struct PreviewAnalytics: AnalyticsTracking, CrashReporting {
        func track(_ event: AnalyticsEvent) {}
        func setCrashKeys(_ keys: CrashKeys) {}
        func recordNonFatal(_ error: DomainError) {}
    }

    @Observable
    private final class PreviewCredit: MemberCreditAccess {
        var memberCredit: MemberCredit?

        init(_ credit: MemberCredit) {
            memberCredit = credit
        }

        func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
            memberCredit.map { .success($0) } ?? .failure(.unknown)
        }
    }

    /// 메뉴의 서버 요청입니다. 내역은 한 페이지를 주고 나머지 요청은 진행 중 모양을 캡처하도록 끝나지 않습니다.
    /// 포크는 `-chatPreviewFails YES`면 1초 뒤 실패합니다.
    private struct PreviewMenu: ChatMenuActions, ChatStarter, AttendanceClaimer, CreditTransactionReader, StoryReporting
    {
        var forkFails = false

        func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void> {
            try await Self.never()
        }

        func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String> {
            try await Self.never()
        }

        func forkChat(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<String> {
            guard forkFails else { return try await Self.never() }
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                throw CancellationError()
            }
            return .failure(.unknown)
        }

        func startChat(
            storyId: String,
            startSettingId: String?,
            personaId: String?
        ) async throws(CancellationError) -> DomainResult<String> {
            try await Self.never()
        }

        func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult> {
            try await Self.never()
        }

        func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
            try await Self.never()
        }

        func transactions(
            after cursor: CreditHistoryCursor?
        ) async throws(CancellationError) -> DomainResult<CreditTransactionPage> {
            let now = Date()
            let items = [
                CreditTransaction(
                    type: .spend,
                    reason: .chatTurn,
                    amount: 30,
                    title: "검은 숲의 기사",
                    createdAt: now,
                    expiresAt: nil
                ),
                CreditTransaction(
                    type: .earn,
                    reason: .attendanceReward,
                    amount: 100,
                    title: nil,
                    createdAt: now.addingTimeInterval(-86_400),
                    expiresAt: nil
                ),
                CreditTransaction(
                    type: .earn,
                    reason: .signupReward,
                    amount: 1000,
                    title: nil,
                    createdAt: now.addingTimeInterval(-172_800),
                    expiresAt: nil
                ),
            ]
            return .success(CreditTransactionPage(items: items, nextCursor: nil))
        }

        private static func never<Value>() async throws(CancellationError) -> Value {
            do {
                try await Task.sleep(for: .seconds(3600))
            } catch {
                throw CancellationError()
            }
            throw CancellationError()
        }
    }
#endif
