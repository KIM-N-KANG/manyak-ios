/// 메인 셸의 하단 탭입니다. 선언 순서가 화면의 탭 순서입니다.
///
/// 원시 값은 선택한 탭을 장면 단위 상태에 저장하는 값이라 바꾸면 시스템 종료 뒤 선택 탭을 복원하지 못합니다.
public enum MainTab: String, CaseIterable, Hashable, Sendable {
    case home
    case chat
    case studio
    case explore
    case my
}

/// 탭 스택에 쌓는 화면 목적지입니다.
///
/// 식별자만 싣고 화면이 그릴 데이터는 목적지에서 다시 읽습니다.
/// 스택은 프로세스 종료 뒤 복원하지 않으므로 저장 형식으로 직렬화하지 않습니다.
public enum Route: Hashable, Sendable {
    // 스토리
    case storyDetail(storyId: String)
    case storySearch
    case storyEdit(storyId: String)

    // 제작
    case createMethod
    /// 간편 제작의 세 단계는 같은 초안 ID를 씁니다. `resume`은 제작 탭 카드로 이어서 연 경우의 카드 출처이고
    /// 새 제작이나 앞 단계에서 넘어왔으면 `nil`입니다.
    case createKeyword(draftId: String, resume: DraftResume?)
    case createStoryline(draftId: String, resume: DraftResume?)
    /// 고른 스토리라인의 순번만 싣고 본문은 목적지에서 다시 읽습니다.
    case createAdditionalInfo(draftId: String, storylineIndex: Int)
    case generalCreate(draftId: String, resume: Bool)
    case generalResubmission(submissionId: String)

    // 채팅
    case chatRoom(chatId: String)

    // 마이
    case creditCharge(initialTab: CreditChargeTab)
    case profileEdit
    case personaList
    /// 스토리 상세에서 왔으면 그 스토리를 실어 만든 뒤 돌아간 상세가 새 페르소나를 고르게 합니다.
    case personaCreate(originStoryId: String?)
    case personaEdit(personaId: String)
    case invite
    case blockedAuthors
    case withdrawal
    case feedback
    case openSourceLicenses

    // 알림과 공지
    case notificationInbox
    case notificationSettings
    case noticeList
    case noticeDetail(noticeId: String)

    // 문서
    case legal(LegalDocument)
}

extension Route {
    /// 회원만 여는 화면인지입니다. 게스트가 열려 하면 앱 타깃의 라우터가 화면 대신 로그인 화면을 엽니다.
    ///
    /// 새 목적지를 더할 때 빠뜨리지 않도록 `default`를 두지 않습니다.
    public var requiresMember: Bool {
        switch self {
        case .storyDetail, .storySearch, .noticeList, .noticeDetail, .legal, .feedback, .openSourceLicenses:
            false
        case .storyEdit, .createMethod, .createKeyword, .createStoryline, .createAdditionalInfo, .generalCreate,
            .generalResubmission, .chatRoom, .creditCharge, .profileEdit, .personaList, .personaCreate, .personaEdit,
            .invite, .blockedAuthors, .withdrawal, .notificationInbox, .notificationSettings:
            true
        }
    }
}

/// 이프 충전 화면을 처음 열 때 고를 탭입니다. 이후 탭 선택은 화면 상태입니다.
public enum CreditChargeTab: Hashable, Sendable {
    case purchase
    case freeCharge
    case history
}

public enum LegalDocument: Hashable, Sendable {
    case terms
    case privacy
}

extension MainTab {
    /// 하단 탭은 탭 루트에서만 보입니다. 화면마다 따로 판정하지 않고 스택에 하나라도 쌓이면 숨깁니다.
    public static func showsTabBar(over stack: [Route]) -> Bool {
        stack.isEmpty
    }
}

/// 제작 탭에서 이어서 연 카드의 출처입니다. 같은 초안 ID의 기기 기록과 서버 초안이 함께 보일 수 있어 둘을 가립니다.
public enum DraftResume: Hashable, Sendable {
    case device
    case server
}
