#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI
    import Synchronization

    /// 채팅방 확인용 화면입니다. 서버 없이 메시지가 여러 개인 방을 열어 스크롤과 앵커를 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-chatPreviewTurns <개수>`로 턴 수(기본 6, 0이면 프롤로그만)를 고릅니다. 방의 `-debugChatSend "<입력>"`으로 보내면
    /// 응답 조각을 `-chatPreviewTokens <개수>`개(기본 60) 0.15초 간격으로 흘린 뒤 확정합니다.
    public struct ChatRoomPreview: View {
        @State private var store: ChatRoomStore

        public init() {
            let defaults = UserDefaults.standard
            let turns =
                defaults.object(forKey: "chatPreviewTurns") == nil ? 6 : defaults.integer(forKey: "chatPreviewTurns")
            let tokens =
                defaults.object(forKey: "chatPreviewTokens") == nil ? 60 : defaults.integer(forKey: "chatPreviewTokens")
            let room = PreviewRoom(turns: turns)
            _store = State(
                wrappedValue: ChatRoomStore(
                    chatId: PreviewRoom.chatId,
                    details: room,
                    streams: PreviewStreams(room: room, tokens: tokens),
                    choices: room,
                    preferences: PreviewPreferences(),
                    trials: nil,
                    analytics: PreviewAnalytics(),
                    clock: SystemClock()
                )
            )
        }

        public var body: some View {
            NavigationStack {
                ChatRoomScreen(store: store, onBack: {})
            }
        }
    }

    /// 방의 확정 상세입니다. 응답을 확정하면 턴을 하나 더합니다.
    private final class PreviewRoom: ChatDetailSource, ChatChoicesGenerating {
        static let chatId = "preview"
        private static let reply =
            "검사장은 한순간 숨소리조차 사라진 듯 *조용해졌다.* 서린은 천천히 고개를 들어 문 쪽을 바라보았다. "
            + "**\"누가 왔어?\"** 낮게 깔린 목소리가 복도 끝까지 번졌다. "

        private let turns: Mutex<[ChatTurn]>

        init(turns count: Int) {
            turns = Mutex(
                (0..<max(0, count)).map { index in
                    ChatTurn(
                        id: Int64(index + 1),
                        userInput: "\(index + 1)번째 입력. 조심스럽게 주변을 둘러본다",
                        aiOutput: String(repeating: Self.reply, count: 3),
                        choices: ["문을 연다", "숨을 죽인다", "서린을 부른다"],
                        reachedEnding: nil
                    )
                }
            )
        }

        func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
            .success(
                ChatDetail(
                    id: Self.chatId,
                    storyId: "preview-story",
                    storyTitle: "0호선",
                    prologue: String(repeating: Self.reply, count: 2),
                    turns: turns.withLock { $0 },
                    suggestedInputs: ["문을 연다", "숨을 죽인다"],
                    generatingTurn: nil,
                    model: "LITE",
                    longResponse: false
                )
            )
        }

        func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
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

        func stream(
            chatId: String,
            _ request: ChatStreamRequest,
            onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
        ) async throws(CancellationError) -> ChatStreamEnd {
            guard case .continue(let userInput, _, _, _) = request else { return .failed }
            await onEvent(.started(generationId: "preview"))
            let pieces = (0..<max(1, tokens)).map { index in
                (index == 0 ? "" : index.isMultiple(of: 5) ? "\n\n" : " ") + "어둠 속에서 무언가 움직였다."
            }
            for piece in pieces {
                do {
                    try await Task.sleep(for: .milliseconds(150))
                } catch {
                    throw CancellationError()
                }
                await onEvent(.token(piece))
            }
            room.confirm(userInput: userInput, aiOutput: pieces.joined())
            return .completed
        }
    }

    private final class PreviewPreferences: ChatDevicePreferences {
        var inputMode: ChatInputMode { .block }
        func setInputMode(_ mode: ChatInputMode) {}
        var choicesEnabled: Bool { true }
        func setChoicesEnabled(_ enabled: Bool) {}
        var realtimeImageEnabled: Bool { false }
        func setRealtimeImageEnabled(_ enabled: Bool) {}
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
