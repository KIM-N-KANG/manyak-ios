import Foundation
import Testing

@testable import ManyakOnboarding

@MainActor
@Suite("가입 온보딩 대기 저장소")
struct StoryOnboardingRepositoryTests {
    @Test("읽기 전에는 모르고 가입하면 바로 대기이며 마치기 전에 앱이 꺼지면 다음 실행에서도 대기다")
    func pendingSurvivesRelaunch() async {
        let suites = makeSuites()
        let signupRun = StoryOnboardingRepository(suites: suites)
        #expect(signupRun.isPending == nil)
        await signupRun.markPending()
        #expect(signupRun.isPending == true)

        let nextRun = StoryOnboardingRepository(suites: suites)
        #expect(nextRun.isPending == nil)
        nextRun.reload()
        #expect(nextRun.isPending == true)
        #expect(nextRun.storeName == "story-onboarding")
    }

    @Test("마치면 이번 실행과 다음 실행 모두 대기가 아니고 대기가 아닐 때 마치기는 아무것도 하지 않는다")
    func completeClearsPending() async {
        let suites = makeSuites()
        let repository = StoryOnboardingRepository(suites: suites)
        repository.reload()
        #expect(repository.isPending == false)
        #expect(!repository.complete())

        await repository.markPending()
        #expect(repository.complete())
        #expect(repository.isPending == false)
        repository.reload()
        #expect(repository.isPending == false)

        let laterRun = StoryOnboardingRepository(suites: suites)
        laterRun.reload()
        #expect(laterRun.isPending == false)
    }

    @Test("로그아웃 정리는 메모리를 비워 다음 회원 루트가 다시 읽게 하고 같은 실행의 새 가입은 다시 대기다")
    func clearUserDataResetsRun() async {
        let suites = makeSuites()
        let repository = StoryOnboardingRepository(suites: suites)
        await repository.markPending()
        repository.complete()
        #expect(await repository.clearUserData())
        #expect(repository.isPending == nil)
        repository.reload()
        #expect(repository.isPending == false)

        await repository.markPending()
        #expect(repository.isPending == true)
    }

    @Test("대기 표시를 회원 suite의 정해진 키에 둔다")
    func storesInMemberSuite() async {
        let suites = makeSuites()
        await StoryOnboardingRepository(suites: suites).markPending()
        #expect(suites.member.bool(forKey: "story_onboarding_pending"))
        #expect(suites.device.object(forKey: "story_onboarding_pending") == nil)
    }
}
