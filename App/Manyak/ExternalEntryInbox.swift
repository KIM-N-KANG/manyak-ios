import ManyakNavigation
import Observation

/// 앱 수준의 외부 진입 보류 칸 하나입니다. 앱 열기 링크와 푸시 탭이 같은 칸에 넣습니다.
///
/// 메모리에만 두어 프로세스가 끝나면 사라집니다. 소비 전 새 진입은 이전 진입을 대체하고 세션이 끝나면 버립니다.
@MainActor
@Observable
final class ExternalEntryInbox {
    private(set) var pending: ExternalEntry?

    func receive(_ entry: ExternalEntry) {
        pending = entry
    }

    /// 소비할 진입을 꺼내고 칸을 비웁니다. 같은 진입을 다시 소비하지 않습니다.
    func take() -> ExternalEntry? {
        defer { pending = nil }
        return pending
    }

    func discard() {
        pending = nil
    }
}
