import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakTesting
import Synchronization

@testable import ManyakOnboarding

final class AnalyticsLog: AnalyticsTracking, CrashReporting {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    var names: [String] {
        events.map(\.name)
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }

    func setCrashKeys(_ keys: CrashKeys) {}

    func recordNonFatal(_ error: DomainError) {}
}

final class FakePopularOriginals: PopularOriginalStories {
    let calls = PendingCalls<[StorySummary]>()

    func popularOriginals() async throws(CancellationError) -> DomainResult<[StorySummary]> {
        try await calls.call()
    }
}

/// 채팅 생성 대역입니다. 받은 요청을 남기고 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeChats: ChatStarter {
    struct Request: Equatable {
        let storyId: String
        let startSettingId: String?
        let personaId: String?
    }

    let calls = PendingCalls<String>()
    private let received = Mutex<[Request]>([])

    var requests: [Request] {
        received.withLock { $0 }
    }

    func startChat(
        storyId: String,
        startSettingId: String?,
        personaId: String?
    ) async throws(CancellationError) -> DomainResult<String> {
        received.withLock { $0.append(Request(storyId: storyId, startSettingId: startSettingId, personaId: personaId)) }
        return try await calls.call()
    }
}

@MainActor
final class CollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}

func story(_ index: Int) -> StorySummary {
    StorySummary(
        id: "s\(index)",
        title: "제목\(index)",
        oneLineIntro: "소개\(index)",
        genres: [],
        thumbnailURL: nil,
        isOriginal: true,
        turnCount: index,
        likeCount: 0,
        authorNickname: nil
    )
}

func makeSuites() -> UserDefaultsSuites {
    let id = UUID().uuidString
    guard let suites = UserDefaultsSuites(deviceSuiteName: "test.device.\(id)", memberSuiteName: "test.member.\(id)")
    else { preconditionFailure("UserDefaults suite를 열지 못했습니다.") }
    return suites
}

/// 온보딩을 보는 동안 바뀌는 회원 여부입니다.
@MainActor
final class MemberFlag {
    var isMember = true
}
