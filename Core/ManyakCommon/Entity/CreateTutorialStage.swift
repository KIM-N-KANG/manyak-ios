/// 간편 제작 첫 진입 안내의 단계입니다. 원시값은 기기 기록과 분석의 `stage` 값이고 웹, Android와 같습니다.
///
/// 순서대로 한 번씩 엽니다. 키워드 화면은 인사와 키워드 두 단계를 받습니다.
public enum CreateTutorialStage: String, CaseIterable, Sendable {
    case intro
    case keyword
    case storyline
    case additionalInfo = "additional-info"
    case completing

    /// 건너뛰었거나 마지막 단계를 마친 기록 값입니다.
    static let doneValue = "done"

    /// 이 단계를 마친 뒤 받을 단계입니다. 마지막 단계면 `nil`입니다.
    var following: CreateTutorialStage? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index + 1 < all.count else { return nil }
        return all[index + 1]
    }

    /// 마지막으로 마친 기록으로 다음에 받을 단계를 정합니다. 기록이 없으면 인사이고, 다 마쳤거나 알 수 없는 값이면 없습니다.
    static func next(after finished: String?) -> CreateTutorialStage? {
        guard let finished else { return .intro }
        return CreateTutorialStage(rawValue: finished)?.following
    }

    /// 다음에 받을 단계(`self`)를 `screen` 화면에서 열 수 있으면 그 단계입니다. 인사는 키워드 화면에서 엽니다.
    /// 초안으로 뒤 단계 화면에 바로 들어와도 앞 단계를 마치기 전에는 열지 않습니다.
    func openable(at screen: CreateTutorialStage?) -> CreateTutorialStage? {
        guard let screen else { return nil }
        if self == screen { return self }
        return self == .intro && screen == .keyword ? .intro : nil
    }
}

/// 안내 진행 기록입니다. 기기 하나에 하나이고 계정과 무관해 로그아웃에도 남습니다. 구현은 제작 기능이 가집니다.
public protocol CreateTutorialProgress: Sendable {
    /// 마지막으로 마친 단계의 원시값 또는 `done`입니다. 기록이 없으면 `nil`입니다.
    var finished: String? { get }
    func recordFinished(_ value: String)
}

/// 안내 절차가 분석으로 알리는 일입니다.
public enum CreateTutorialReport: Equatable, Sendable {
    case stepViewed(CreateTutorialStage)
    case skipped(CreateTutorialStage)
    /// 마지막 단계를 닫았습니다. 오리지널 스토리 보기로 닫았으면 `toOriginals`입니다.
    case completed(toOriginals: Bool)
}
