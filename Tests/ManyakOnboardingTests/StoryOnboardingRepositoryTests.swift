import Foundation
import Testing

@testable import ManyakOnboarding

@MainActor
@Suite("온보딩 기록")
struct StoryOnboardingRepositoryTests {
    @Test("기기에 기록이 없으면 온보딩을 보이고 마치면 이번 실행과 다음 실행 모두 보이지 않는다")
    func seenOncePerDevice() {
        let suites = makeSuites()
        let repository = StoryOnboardingRepository(suites: suites)
        #expect(repository.isPending)
        // 마치기 전에 앱이 꺼지면 다음 실행에서도 보입니다.
        #expect(StoryOnboardingRepository(suites: suites).isPending)

        repository.complete()
        repository.complete()

        #expect(!repository.isPending)
        #expect(!StoryOnboardingRepository(suites: suites).isPending)
    }

    @Test("회원 데이터를 지워도 기록이 남도록 기기 suite의 정해진 키에 둔다")
    func survivesUserDataCleanup() async {
        let suites = makeSuites()
        let repository = StoryOnboardingRepository(suites: suites)
        repository.complete()

        #expect(await suites.memberCleanup.clearUserData())

        #expect(!repository.isPending)
        #expect(suites.device.bool(forKey: "story_onboarding_seen"))
        #expect(suites.member.object(forKey: "story_onboarding_seen") == nil)
    }
}
