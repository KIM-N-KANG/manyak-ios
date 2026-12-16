import Observation

/// 간편 제작 첫 진입 안내의 여는 판정과 기록 절차입니다. 간편 제작 세 화면과 제작 탭의 Store가 하나씩 만들어 가집니다.
///
/// 화면은 보이는 동안 "지금 안내를 받을 수 있으면 자기 단계, 아니면 `nil`"을 바뀔 때마다 `drive(screen:)`로 넘깁니다.
/// 열린 단계는 화면 상태와 따로 여기서 가지므로 테마, 글자 크기 변경과 백그라운드 복귀에 남습니다.
/// 기록은 버튼과 VoiceOver 닫기 동작으로 닫을 때만 씁니다. 열린 채 떠나면 같은 단계를 다음에 다시 엽니다.
@MainActor
@Observable
public final class CreateTutorialController {
    /// 화면이 준비된 뒤 여는 데까지 기다리는 시간입니다. 그 사이 화면이 바뀌면 열지 않습니다.
    public static let openDelay = Duration.milliseconds(200)

    /// 열린 단계입니다.
    public private(set) var stage: CreateTutorialStage?

    @ObservationIgnored private let progress: (any CreateTutorialProgress)?
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private let report: (CreateTutorialReport) -> Void
    /// 다음에 받을 단계입니다. 화면 조건을 처음 받을 때 한 번 읽고 마칠 때마다 메모리에서 바로 바꿉니다.
    /// 제작 탭 Store는 앱이 켜져 있는 동안 살아 있으므로, 조건이 없는 동안 읽으면 그 뒤 간편 제작에서 마친 단계를 놓칩니다.
    private var next: CreateTutorialStage?
    @ObservationIgnored private var hasLoaded = false

    /// - Parameter progress: 없으면 안내를 열지 않습니다. 안내를 다루지 않는 테스트와 미리보기가 넘기지 않습니다.
    public init(
        progress: (any CreateTutorialProgress)?,
        clock: any AppClock,
        report: @escaping (CreateTutorialReport) -> Void
    ) {
        self.progress = progress
        self.clock = clock
        self.report = report
    }

    /// `screen` 화면에서 열 단계가 남았거나 열려 있습니다. 화면이 준비되기 전에도 참이라, 대화창과 겹칠 안내를 미리 미룰 수 있습니다.
    public func expectsDialog(at screen: CreateTutorialStage) -> Bool {
        if stage != nil { return true }
        let upcoming = hasLoaded ? next : progress.flatMap { CreateTutorialStage.next(after: $0.finished) }
        return upcoming?.openable(at: screen) != nil
    }

    /// 화면 조건이 이 단계를 받을 수 있으면 잠시 기다린 뒤 엽니다. 부른 작업이 취소되면(화면 조건이 바뀌었거나 화면이
    /// 숨겨짐) 열지 않습니다. 이미 열려 있으면 아무것도 하지 않습니다.
    public func drive(screen: CreateTutorialStage?) async {
        guard stage == nil, screen != nil else { return }
        if !hasLoaded {
            hasLoaded = true
            next = progress.flatMap { CreateTutorialStage.next(after: $0.finished) }
        }
        guard let target = next?.openable(at: screen) else { return }
        do {
            try await clock.sleep(for: Self.openDelay)
        } catch {
            return
        }
        guard !Task.isCancelled, stage == nil else { return }
        show(target)
    }

    /// 오른쪽 주 버튼입니다. 인사의 시작하기는 대화창을 닫지 않고 키워드 단계로 바꿉니다.
    public func primary() {
        guard let stage else { return }
        switch stage {
        case .intro:
            next = .keyword
            progress?.recordFinished(CreateTutorialStage.intro.rawValue)
            show(.keyword)
        case .completing:
            report(.completed(toOriginals: true))
            finishAll()
        case .keyword, .storyline, .additionalInfo:
            next = stage.following
            self.stage = nil
            progress?.recordFinished(stage.rawValue)
        }
    }

    /// 왼쪽 보조 버튼입니다. 인사의 건너뛰기와 완성 중의 닫기는 안내 전체를 마칩니다. 보조 버튼이 없는 단계에서는 무시합니다.
    public func secondary() {
        guard let stage else { return }
        switch stage {
        case .intro:
            report(.skipped(.intro))
            finishAll()
        case .completing:
            report(.completed(toOriginals: false))
            finishAll()
        case .keyword, .storyline, .additionalInfo:
            return
        }
    }

    private func finishAll() {
        next = nil
        stage = nil
        progress?.recordFinished(CreateTutorialStage.doneValue)
    }

    private func show(_ target: CreateTutorialStage) {
        stage = target
        report(.stepViewed(target))
    }
}
