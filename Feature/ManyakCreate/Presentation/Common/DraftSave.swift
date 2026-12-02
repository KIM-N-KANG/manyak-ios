import Foundation

/// 헤더의 임시 저장 버튼 상태입니다. 요청 중과 성공 뒤 잠시 잠기고, 그동안 편집해도 잠금을 유지합니다.
public struct DraftSaveState: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case idle
        case saving
        /// 성공 뒤 잠금입니다. `DraftSaveState.lockDuration`이 지나면 `idle`로 돌아갑니다.
        case saved
    }

    static let lockDuration = Duration.seconds(2)

    public var status: Status = .idle
    /// 다른 곳에서 먼저 저장해 사용자의 선택을 기다립니다. 덮어쓰면 이 version을 기준으로 저장합니다.
    public var conflictVersion: Int64?

    public init(status: Status = .idle, conflictVersion: Int64? = nil) {
        self.status = status
        self.conflictVersion = conflictVersion
    }

    /// 사용자가 누른 저장의 결과를 버튼 상태와 알릴 문구로 바꿉니다. `nil`은 저장할 세션이 없어진 경우입니다.
    static func after(_ result: DraftSaveResult?) -> (state: DraftSaveState, notice: DraftSaveNotice?) {
        switch result {
        case .saved: (DraftSaveState(status: .saved), .saved)
        case .conflict(let version): (DraftSaveState(conflictVersion: version), nil)
        case .failed(let failure): (DraftSaveState(), .failed(failure))
        case nil: (DraftSaveState(), nil)
        }
    }
}

/// 사용자가 누른 임시 저장의 결과 알림입니다. 백그라운드 저장은 알리지 않습니다.
public enum DraftSaveNotice: Equatable, Sendable {
    case saved
    case failed(DraftSaveFailure)

    public var text: String {
        switch self {
        case .saved: CreateText.text("create_draft_saved")
        case .failed(.general): CreateText.text("general_editor_draft_failed")
        case .failed(.limitExceeded): CreateText.text("general_editor_draft_limit")
        case .failed(.tooLarge): CreateText.text("general_editor_draft_too_large")
        }
    }
}
