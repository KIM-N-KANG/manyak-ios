/// 무료 충전 탭의 출석 버튼 표시입니다. 문구와 활성 여부를 한 값으로 정해 화면과 Store가 따로 판정하지 않습니다.
enum AttendanceButton: Equatable {
    /// 오늘 출석하지 않았습니다. "출석 하기"를 누를 수 있습니다.
    case available
    /// 출석 여부를 아직 모릅니다. 이미 출석한 회원이 누르지 않도록 "출석 하기"를 비활성으로 둡니다.
    case unknown
    /// 요청 중입니다. 스피너 대신 문구를 "출석 체크 중"으로 바꾸고 잠급니다.
    case claiming
    /// "출석 완료" 비활성입니다.
    case attended

    init(attendedToday: Bool?, isClaiming: Bool) {
        if isClaiming {
            self = .claiming
        } else {
            switch attendedToday {
            case .none: self = .unknown
            case .some(true): self = .attended
            case .some(false): self = .available
            }
        }
    }

    var isEnabled: Bool {
        self == .available
    }
}
