import Foundation
import ManyakCommon

// UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
// 이 타입은 생성 뒤 바뀌지 않는 참조만 들고 있습니다.

/// 간편 제작 첫 진입 안내의 진행 기록을 기기 suite에 둡니다. 키 이름과 값은 Android DataStore와 같고 출시 뒤 바꾸지
/// 않습니다. 계정과 무관한 기록이라 회원 정리 대상이 아닙니다.
public struct CreateTutorialStore: CreateTutorialProgress, @unchecked Sendable {
    static let stageKey = "create_tutorial_stage"

    private let defaults: UserDefaults

    /// - Parameter defaults: 기기 suite입니다.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var finished: String? {
        defaults.string(forKey: Self.stageKey)
    }

    public func recordFinished(_ value: String) {
        defaults.set(value, forKey: Self.stageKey)
    }
}
