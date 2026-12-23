import Foundation
import ManyakChat
import ManyakCreate
import ManyakCredit
import ManyakDesignSystem
import ManyakHome
import ManyakLegal
import ManyakMy
import ManyakNavigation
import ManyakNotice
import ManyakNotification
import ManyakReport
import ManyakStory
import ManyakStudio
import SwiftUI

/// 탭 스택에 쌓는 화면을 라우트 값으로 고르는 조립 지점입니다.
///
/// 기능 작업은 자기 라우트의 자리 표시를 기능 화면으로 바꾸고 화면이 받는 이동 콜백을 `navigator`에서 꺼내 넘깁니다.
/// 새 화면은 `ManyakNavigation`의 `Route`에 경우를 더한 뒤 여기에 연결합니다. 하단 탭은 셸이 숨깁니다.
struct RouteScreen: View {
    let route: Route
    let services: AppServices
    let navigator: TabNavigator
    /// 온보딩 스택의 상세는 채팅방을 쌓지 않고 온보딩을 마칩니다. 메인 셸에서는 `nil`입니다.
    var onStoryChatStarted: ((_ storyId: String, _ chatId: String) -> Void)?

    var body: some View {
        screen
            // 하위 화면 제목은 가운데가 아니라 시스템 뒤로 버튼 바로 오른쪽에 둡니다. 뒤로 버튼에는 앞 화면 제목을 붙이지 않습니다.
            .toolbarRole(.editor)
    }

    @ViewBuilder
    private var screen: some View {
        switch route {
        case .legal(let document):
            LegalDocumentScreen(document: document, links: services.links, analytics: services.analytics)
        case .creditCharge(let initialTab):
            CreditChargeScreen(
                store: CreditChargeStore(
                    initialTab: initialTab,
                    members: services.memberProfiles,
                    policy: services.creditPolicy,
                    attendance: CreditAPI(client: services.authorizedClient),
                    transactions: CreditAPI(client: services.authorizedClient),
                    purchases: services.creditPurchases,
                    refreshLimiter: services.creditRefreshLimiter,
                    analytics: services.analytics
                )
            ) {
                MyInviteMenuRow(inviteReward: services.creditPolicy.policy?.inviteReward) {
                    navigator.push(.invite)
                }
            }
        case .notificationInbox:
            InboxScreen(
                store: InboxStore(
                    api: services.inboxAPI,
                    counter: services.notificationUnread,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                now: services.clock.now,
                onNavigate: { destination in
                    switch destination {
                    case .push(let routes): routes.forEach(navigator.push)
                    // 알림함을 연 탭을 루트로 되돌린 뒤 제작 탭 루트를 엽니다.
                    case .studio: navigator.returnToRoot(.studio, .notificationInbox)
                    }
                },
                onOpenSettings: { navigator.push(.notificationSettings) }
            )
        case .notificationSettings:
            NotificationSettingsScreen(
                store: NotificationSettingsStore(
                    api: PushSettingsAPI(client: services.authorizedClient),
                    authorizer: SystemNotificationAuthorization(),
                    clock: services.clock
                )
            )
        case .noticeList:
            NoticeListScreen(
                store: NoticeListStore(api: NoticeAPI(client: services.httpClient)),
                record: services.noticeReads,
                now: services.clock.now,
                onOpenNotice: { navigator.push(.noticeDetail(noticeId: $0)) }
            )
        case .noticeDetail(let noticeId):
            NoticeDetailScreen(
                store: NoticeDetailStore(
                    noticeId: noticeId,
                    api: NoticeAPI(client: services.httpClient),
                    record: services.noticeReads
                ),
                // 외부 진입은 목록을 먼저 쌓고 상세를 쌓으므로 뒤로가 목록입니다.
                onBackToList: navigator.pop
            )
        case .profileEdit:
            ProfileEditScreen(
                store: ProfileEditStore(profiles: services.memberProfiles, analytics: services.analytics),
                onClose: navigator.pop
            )
        case .personaList:
            PersonaListScreen(
                store: PersonaListStore(personas: services.personas, analytics: services.analytics),
                onNavigate: navigator.push
            )
        case .personaCreate(let originStoryId):
            personaForm(.create(originStoryId: originStoryId))
        case .personaEdit(let personaId):
            personaForm(.edit(personaId: personaId))
        case .invite:
            InviteScreen(
                store: InviteStore(
                    api: InviteAPI(client: services.authorizedClient),
                    profiles: services.memberProfiles,
                    policy: services.creditPolicy,
                    analytics: services.analytics,
                    shareURL: services.webURL
                )
            )
        case .blockedAuthors:
            BlockedAuthorListScreen(
                store: BlockedAuthorListStore(
                    api: BlockedAuthorAPI(client: services.authorizedClient, requests: services.authorBlockRequests)
                )
            )
        case .withdrawal:
            WithdrawalScreen(
                store: WithdrawalStore(
                    api: WithdrawalAPI(client: services.authorizedClient),
                    analytics: services.analytics,
                    endSession: { [services] in services.finishWithdrawal() }
                )
            )
        case .feedback:
            FeedbackScreen(
                store: FeedbackStore(
                    api: FeedbackAPI(client: services.optionalAuthClient, appVersion: services.appVersion),
                    analytics: services.analytics
                )
            )
        case .storyDetail(let storyId):
            StoryDetailScreen(
                store: StoryDetailStore(
                    storyId: storyId,
                    details: StoryDetailAPI(client: services.optionalAuthClient),
                    likes: StoryLikeAPI(client: services.authorizedClient),
                    deletion: StoryDeletionAPI(client: services.authorizedClient),
                    authorBlocks: AuthorBlockAPI(
                        client: services.authorizedClient,
                        requests: services.authorBlockRequests
                    ),
                    reports: services.reportSubmitter,
                    personas: services.personas,
                    chats: ChatStartAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                    analytics: services.analytics,
                    clock: services.clock,
                    isMember: { services.access.isMember }
                ),
                onEdit: { navigator.push(.storyEdit(storyId: $0)) },
                // 지운 상세와 그 위 화면을 걷고 제작 탭 루트에서 목록을 봅니다.
                onDeleted: { navigator.returnToRoot(.studio, .storyDetail(storyId: storyId)) },
                // 요청하는 동안 외부 진입이 다른 화면을 쌓았을 수 있어 맨 위가 아니라 이 상세를 뺍니다.
                onAuthorBlocked: { navigator.remove(.storyDetail(storyId: storyId)) },
                onOpenChat: { chatId in
                    if let onStoryChatStarted {
                        onStoryChatStarted(storyId, chatId)
                    } else {
                        navigator.push(.chatRoom(chatId: chatId))
                    }
                },
                onCreatePersona: { navigator.push(.personaCreate(originStoryId: storyId)) },
                onLoginRequired: { services.access.requestLogin(then: $0) }
            )
        case .storySearch:
            StorySearchScreen(
                store: StorySearchStore(
                    pages: services.storyLists,
                    genres: services.storyLists,
                    recents: services.recentStorySearches,
                    authorBlocks: services.authorBlockRequests.changes,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) }
            )
        case .openSourceLicenses:
            OpenSourceLicensesScreen(licenses: OpenSourceLicense.bundled())
        case .chatRoom(let chatId):
            ChatRoomRoute(
                store: ChatRoomStore(
                    chatId: chatId,
                    details: ChatRoomAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                    models: ChatRoomAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                    streams: ChatStreamAPI(
                        client: services.authorizedClient,
                        clock: services.clock,
                        listChanges: services.chatListChanges
                    ),
                    choices: ChatRoomAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                    preferences: services.chatPreferences,
                    trials: services.trials,
                    credits: services.memberProfiles,
                    policies: services.creditPolicy,
                    menu: ChatRoomMenuServices(
                        actions: ChatRoomAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                        starter: ChatStartAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                        attendance: CreditAPI(client: services.authorizedClient),
                        transactions: CreditAPI(client: services.authorizedClient),
                        reports: services.reportSubmitter,
                        webURL: services.webURL
                    ),
                    analytics: services.analytics,
                    clock: services.clock
                )
            ) { destination in
                switch destination {
                case .creditCharge: navigator.push(.creditCharge(initialTab: .purchase))
                case .replaceChat(let newChatId):
                    navigator.replace(.chatRoom(chatId: chatId), .chatRoom(chatId: newChatId))
                // 지운 방과 그 위 화면을 걷고 채팅 탭 루트에서 목록을 봅니다.
                case .chatDeleted: navigator.returnToRoot(.chat, .chatRoom(chatId: chatId))
                }
            }
            // 방을 바꾸면 스택의 같은 자리에서 라우트 값만 달라집니다. 정체성을 방마다 나누지 않으면 지난 방의 Store가 남습니다.
            .id(chatId)
        case .createMethod:
            CreateMethodScreen(
                analytics: services.analytics,
                onSelectSimple: {
                    navigator.push(.createKeyword(draftId: UUID().uuidString.lowercased(), resume: nil))
                },
                onSelectGeneral: {
                    navigator.push(.generalCreate(draftId: UUID().uuidString.lowercased(), resume: false))
                }
            )
        case .createKeyword(let draftId, let resume):
            KeywordScreen(
                store: KeywordStore(
                    draftId: draftId,
                    resume: resume?.simpleDraftResume,
                    catalog: SimpleCreationAPI(client: services.httpClient),
                    progress: services.creationProgress,
                    tutorial: services.createTutorial,
                    sessions: services.creationSessions,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onOpenStoryline: { navigator.replaceTop(.createStoryline(draftId: $0, resume: nil)) },
                onClose: { navigator.returnToRoot(.studio, .createMethod) }
            )
        case .createStoryline(let draftId, let resume):
            StorylineScreen(
                store: StorylineStore(
                    draftId: draftId,
                    resume: resume?.simpleDraftResume,
                    requests: StorylineAPI(client: services.authorizedClient),
                    progress: services.creationProgress,
                    catalog: SimpleCreationAPI(client: services.httpClient),
                    tutorial: services.createTutorial,
                    sessions: services.creationSessions,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onOpenAdditionalInfo: { navigator.push(.createAdditionalInfo(draftId: $0, storylineIndex: $1)) },
                onRestartAtKeyword: { navigator.replaceTop(.createKeyword(draftId: $0, resume: nil)) },
                onClose: { navigator.returnToRoot(.studio, .createMethod) }
            )
        case .createAdditionalInfo(let draftId, let storylineIndex):
            AdditionalInfoScreen(
                store: AdditionalInfoStore(
                    draftId: draftId,
                    storylineIndex: storylineIndex,
                    progress: services.creationProgress,
                    artStyles: SimpleCreationAPI(client: services.httpClient),
                    sessions: services.creationSessions,
                    policy: services.creditPolicy,
                    trials: services.trials,
                    members: services.memberProfiles,
                    attendance: CreditAPI(client: services.authorizedClient),
                    tutorial: services.createTutorial,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onReturnToStoryline: navigator.pop,
                // 완성 요청을 남긴 뒤 제작 탭 루트로 돌아가 완성 중 카드를 봅니다.
                onComplete: { _ in navigator.returnToRoot(.studio, .createMethod) },
                // 충전에서 뒤로 가면 초안 카드가 있는 제작 탭 루트로 돌아오게 퍼널을 걷고 그 위에 충전을 엽니다.
                onOpenCreditCharge: {
                    navigator.returnToRoot(.studio, .createMethod)
                    navigator.push(.creditCharge(initialTab: .purchase))
                },
                onClose: { navigator.returnToRoot(.studio, .createMethod) }
            )
        case .generalCreate(let draftId, let resume):
            generalForm(.create(draftId: draftId, resume: resume), flowStart: .createMethod)
        case .generalResubmission(let submissionId):
            generalForm(.resubmission(submissionId: submissionId), flowStart: route)
        case .storyEdit(let storyId):
            // 수정은 수정 라우트만 걷고 진입한 상세나 제작 탭으로 돌아갑니다. 상세는 다시 보일 때 새로 읽습니다.
            GeneralCreateScreen(store: generalStore(.edit(storyId: storyId)), onClose: navigator.pop)
        default:
            RoutePlaceholder()
        }
    }

    private func generalStore(_ entry: GeneralFormEntry) -> GeneralCreateStore {
        GeneralCreateStore(
            entry: entry,
            client: services.authorizedClient,
            catalog: SimpleCreationAPI(client: services.httpClient),
            progress: services.creationProgress,
            chats: ChatStartAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
            watch: services.generalReviewWatch,
            analytics: services.analytics,
            clock: services.clock
        )
    }

    /// 신규 등록과 재제출입니다. 닫으면 제작 흐름을 걷고 제작 탭 루트로 갑니다. 승인되면 그 자리에 상세를 두고
    /// 만든 채팅이 있으면 그 위에 엽니다. 상세에서 뒤로 가면 제작 탭 루트입니다.
    private func generalForm(_ entry: GeneralFormEntry, flowStart: Route) -> some View {
        GeneralCreateScreen(
            store: generalStore(entry),
            onClose: { navigator.returnToRoot(.studio, flowStart) },
            onOpenStory: { storyId, chatId in
                navigator.returnToRoot(.studio, flowStart)
                navigator.pushRoutes([.storyDetail(storyId: storyId)] + (chatId.map { [.chatRoom(chatId: $0)] } ?? []))
            }
        )
    }

    private func personaForm(_ mode: PersonaFormMode) -> some View {
        PersonaFormScreen(
            store: PersonaFormStore(mode: mode, personas: services.personas, analytics: services.analytics),
            onClose: navigator.pop
        )
    }
}

extension DraftResume {
    fileprivate var simpleDraftResume: SimpleDraftResume {
        switch self {
        case .device: .device
        case .server: .server
        }
    }
}

/// 기능 화면이 들어오기 전의 하위 화면입니다. 시스템 뒤로 버튼만 있습니다.
private struct RoutePlaceholder: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        theme.colors.surface
            .ignoresSafeArea()
            .toolbarTitleDisplayMode(.inline)
    }
}

/// 채팅방에 장면 단계를 전달합니다. 알림 센터나 앱 전환기처럼 `inactive`에만 머무는 전환은 수신을 끊지 않습니다.
private struct ChatRoomRoute: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: ChatRoomStore
    let onNavigate: (ChatRoomDestination) -> Void

    init(store: ChatRoomStore, onNavigate: @escaping (ChatRoomDestination) -> Void) {
        _store = State(wrappedValue: store)
        self.onNavigate = onNavigate
    }

    var body: some View {
        ChatRoomScreen(store: store, onNavigate: onNavigate)
            .onChange(of: scenePhase) { old, new in
                if new == .background {
                    store.send(.enteredBackground)
                } else if old == .background {
                    store.send(.leftBackground)
                }
            }
    }
}
