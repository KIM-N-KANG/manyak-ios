import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon

@MainActor
@Suite("간편 제작 첫 진입 안내 절차")
struct CreateTutorialControllerTests {
    private let clock = ManualClock()
    private let log = ReportLog()
    private var reports: [CreateTutorialReport] { log.reports }

    private func makeController(finished: String?) -> (CreateTutorialController, FakeTutorialProgress) {
        let progress = FakeTutorialProgress(finished: finished)
        let controller = CreateTutorialController(progress: progress, clock: clock) { [log] in log.append($0) }
        return (controller, progress)
    }

    /// 화면 조건을 넘기고 열기 전 대기를 끝까지 보낸 뒤 열린 단계를 돌려줍니다.
    private func open(_ controller: CreateTutorialController, at screen: CreateTutorialStage) async {
        let drive = Task { await controller.drive(screen: screen) }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: CreateTutorialController.openDelay)
        await drive.value
    }

    @Test("기록 값과 단계 순서는 Android와 같고 마친 단계 다음을 받는다")
    func nextStage() {
        #expect(
            CreateTutorialStage.allCases.map(\.rawValue) == [
                "intro", "keyword", "storyline", "additional-info", "completing",
            ]
        )
        #expect(CreateTutorialStage.next(after: nil) == .intro)
        #expect(CreateTutorialStage.next(after: "intro") == .keyword)
        #expect(CreateTutorialStage.next(after: "keyword") == .storyline)
        #expect(CreateTutorialStage.next(after: "storyline") == .additionalInfo)
        #expect(CreateTutorialStage.next(after: "additional-info") == .completing)
        #expect(CreateTutorialStage.next(after: "completing") == nil)
        #expect(CreateTutorialStage.next(after: "done") == nil)
        #expect(CreateTutorialStage.next(after: "unknown") == nil)
    }

    @Test("인사는 키워드 화면에서 열리고 나머지 단계는 자기 화면에서만 열린다")
    func openableScreens() {
        #expect(CreateTutorialStage.intro.openable(at: .keyword) == .intro)
        #expect(CreateTutorialStage.intro.openable(at: .storyline) == nil)
        #expect(CreateTutorialStage.storyline.openable(at: .storyline) == .storyline)
        #expect(CreateTutorialStage.storyline.openable(at: .keyword) == nil)
        #expect(CreateTutorialStage.completing.openable(at: nil) == nil)
    }

    @Test("화면 조건을 받고 200ms 뒤에 인사를 열고 노출을 한 번 보낸다")
    func opensAfterDelay() async {
        let (controller, _) = makeController(finished: nil)
        let drive = Task { await controller.drive(screen: .keyword) }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(199))
        #expect(controller.stage == nil)
        clock.advance(by: .milliseconds(1))
        await drive.value
        #expect(controller.stage == .intro)
        #expect(reports == [.stepViewed(.intro)])

        // 열린 채 화면 조건이 다시 와도 새로 열거나 노출을 다시 보내지 않습니다.
        await controller.drive(screen: .keyword)
        #expect(clock.pendingSleepCount == 0)
        #expect(reports == [.stepViewed(.intro)])
    }

    @Test("기다리는 사이 화면 조건이 바뀌어 작업이 취소되면 열지 않는다")
    func cancelledBeforeOpening() async {
        let (controller, _) = makeController(finished: nil)
        let drive = Task { await controller.drive(screen: .keyword) }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        drive.cancel()
        await drive.value
        clock.advance(by: CreateTutorialController.openDelay)
        #expect(controller.stage == nil)
        #expect(reports.isEmpty)
    }

    @Test("화면이 준비되기 전부터 마지막 단계를 닫을 때까지 그 화면의 대화창을 기다린다")
    func expectsDialogUntilClosed() async {
        let (controller, _) = makeController(finished: nil)
        #expect(controller.expectsDialog(at: .keyword))
        #expect(!controller.expectsDialog(at: .storyline))

        await open(controller, at: .keyword)
        controller.primary()
        #expect(controller.expectsDialog(at: .keyword))
        controller.primary()
        #expect(!controller.expectsDialog(at: .keyword))
        #expect(controller.expectsDialog(at: .storyline))
    }

    @Test("안내를 모두 마친 기기에서는 어느 화면에서도 대화창을 기다리지 않는다")
    func expectsNothingWhenDone() {
        let (controller, _) = makeController(finished: "done")
        #expect(CreateTutorialStage.allCases.allSatisfy { !controller.expectsDialog(at: $0) })
    }

    @Test("시작하기는 대화창을 닫지 않고 키워드 단계로 바꾸며 인사를 마친 것으로 기록한다")
    func startMovesToKeyword() async {
        let (controller, progress) = makeController(finished: nil)
        await open(controller, at: .keyword)
        controller.primary()
        #expect(controller.stage == .keyword)
        #expect(progress.recorded == ["intro"])
        #expect(reports == [.stepViewed(.intro), .stepViewed(.keyword)])

        controller.secondary()
        #expect(controller.stage == .keyword)
        controller.primary()
        #expect(controller.stage == nil)
        #expect(progress.recorded == ["intro", "keyword"])
    }

    @Test("건너뛰기는 안내 전체를 마치고 다시 열지 않는다")
    func skipFinishesAll() async {
        let (controller, progress) = makeController(finished: nil)
        await open(controller, at: .keyword)
        controller.secondary()
        #expect(controller.stage == nil)
        #expect(progress.recorded == ["done"])
        #expect(reports == [.stepViewed(.intro), .skipped(.intro)])

        await controller.drive(screen: .keyword)
        #expect(clock.pendingSleepCount == 0)
        #expect(controller.stage == nil)
    }

    @Test("인사를 마치지 않았으면 스토리라인 화면에서 열지 않는다")
    func laterScreenWaitsForIntro() async {
        let (controller, _) = makeController(finished: nil)
        await controller.drive(screen: .storyline)
        #expect(clock.pendingSleepCount == 0)
        #expect(controller.stage == nil)
    }

    @Test("완성 중 단계의 오리지널 스토리 보기와 닫기는 완료를 보내고 안내를 마친다", arguments: [true, false])
    func completingFinishes(toOriginals: Bool) async {
        let (controller, progress) = makeController(finished: "additional-info")
        await open(controller, at: .completing)
        #expect(controller.stage == .completing)
        if toOriginals { controller.primary() } else { controller.secondary() }
        #expect(controller.stage == nil)
        #expect(progress.recorded == ["done"])
        #expect(reports == [.stepViewed(.completing), .completed(toOriginals: toOriginals)])
    }

    @Test("화면 조건이 없는 동안에는 기록을 읽지 않아 그 뒤 다른 화면에서 마친 단계를 이어 받는다")
    func readsOnFirstScreen() async {
        let progress = FakeTutorialProgress(finished: nil)
        let controller = CreateTutorialController(progress: progress, clock: clock) { [log] in log.append($0) }
        await controller.drive(screen: nil)
        progress.finished = "additional-info"
        await open(controller, at: .completing)
        #expect(controller.stage == .completing)
    }

    @Test("기록 저장소가 없으면 열지 않는다")
    func withoutProgressNeverOpens() async {
        let controller = CreateTutorialController(progress: nil, clock: clock) { _ in }
        await controller.drive(screen: .keyword)
        #expect(clock.pendingSleepCount == 0)
        #expect(controller.stage == nil)
    }
}

private final class ReportLog: Sendable {
    private let items = Mutex<[CreateTutorialReport]>([])

    var reports: [CreateTutorialReport] { items.withLock { $0 } }

    func append(_ report: CreateTutorialReport) {
        items.withLock { $0.append(report) }
    }
}

private final class FakeTutorialProgress: CreateTutorialProgress {
    private let stored: Mutex<String?>
    private let log = Mutex<[String]>([])

    init(finished: String?) {
        stored = Mutex(finished)
    }

    var finished: String? {
        get { stored.withLock { $0 } }
        set { stored.withLock { $0 = newValue } }
    }

    var recorded: [String] { log.withLock { $0 } }

    func recordFinished(_ value: String) {
        log.withLock { $0.append(value) }
    }
}
