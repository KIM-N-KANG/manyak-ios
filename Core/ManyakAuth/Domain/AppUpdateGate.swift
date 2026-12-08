import Foundation
import ManyakCommon
import Observation

/// 서버의 iOS 앱 버전 정책을 읽는 포트입니다. 인증 없이 부르고 최소 버전보다 낮은 앱도 거절당하지 않습니다.
public protocol AppVersionPolicySource: Sendable {
    func policy() async throws(CancellationError) -> DomainResult<AppVersionPolicy>
}

/// 권장 업데이트 안내를 닫은 기록의 저장 포트입니다. 기기 기록이라 로그아웃해도 남습니다.
public protocol AppUpdateDismissals: Sendable {
    func lastDismissal() -> AppUpdateDismissal?
    func record(_ dismissal: AppUpdateDismissal)
}

/// 앱 버전 정책으로 업데이트 안내를 정하는 앱 수명 객체입니다.
///
/// 앱 시작과 포그라운드 복귀 때 `check()`로 정책을 다시 읽습니다. 정책 조회가 실패하면 지금 안내를 그대로 두므로
/// 처음부터 실패하면 아무것도 막지 않습니다. 어느 요청이든 426을 받으면 정책을 기다리지 않고 필수 업데이트로 바꿉니다.
@MainActor
@Observable
public final class AppUpdateGate {
    /// 닫은 권장 안내를 다시 띄우지 않는 시간입니다.
    public static let dismissalInterval: TimeInterval = 24 * 60 * 60

    public private(set) var prompt: AppUpdatePrompt?
    /// 정책을 읽는 중입니다. 필수 업데이트 화면의 버튼이 진행 표시를 둡니다.
    public private(set) var isChecking = false

    @ObservationIgnored private let currentVersion: AppVersion?
    @ObservationIgnored private let policies: any AppVersionPolicySource
    @ObservationIgnored private let dismissals: any AppUpdateDismissals
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private let updateRequired: AsyncStream<Void>
    /// 마지막으로 받은 정책의 스토어 링크입니다. 426으로 필수 업데이트를 띄울 때 씁니다.
    @ObservationIgnored private var storeURL: URL?
    /// 정책을 읽는 동안 426을 받았습니다. 그 응답은 426 전의 정책일 수 있어 따르지 않고 다시 읽습니다.
    @ObservationIgnored private var requiredWhileReading = false
    /// 지금 읽는 중인 조회입니다. 겹쳐 부른 쪽은 새로 읽지 않고 이 조회가 끝나기를 기다립니다.
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// 필수 화면 버튼이 링크를 받는 중입니다. 연달아 누른 것은 한 번으로 봅니다.
    @ObservationIgnored private var isResolvingLink = false

    /// - Parameters:
    ///   - currentVersion: 이 앱의 마케팅 버전입니다. 형식이 아니면 정책으로 판정하지 않고 426만 따릅니다.
    ///   - updateRequired: 요청 계층이 426을 받을 때마다 값을 냅니다.
    public init(
        currentVersion: String,
        policies: any AppVersionPolicySource,
        dismissals: any AppUpdateDismissals,
        clock: any AppClock,
        updateRequired: AsyncStream<Void>
    ) {
        self.currentVersion = AppVersion(currentVersion)
        self.policies = policies
        self.dismissals = dismissals
        self.clock = clock
        self.updateRequired = updateRequired
    }

    /// 정책을 다시 읽어 안내를 정합니다. 이미 읽는 중이면 새로 읽지 않고 그 조회가 끝나기를 기다립니다.
    public func check() async {
        if let reading { return await reading.value }
        isChecking = true
        // 끝 정리를 조회 안에서 해야, 기다리던 쪽이 깨어나 바로 다시 부를 때 끝난 조회에 붙지 않습니다.
        let task = Task {
            repeat {
                requiredWhileReading = false
                guard await readPolicy() else { break }
            } while requiredWhileReading
            reading = nil
            isChecking = false
        }
        reading = task
        await task.value
    }

    /// 정책을 한 번 읽어 안내에 반영합니다. 정책 소스가 취소 오류를 던지면 `false`입니다.
    /// 조회는 부른 쪽과 따로 도는 작업이라 부른 쪽을 취소해도 끝까지 읽습니다. 앱 수명 객체라 멈출 일이 없습니다.
    private func readPolicy() async -> Bool {
        let result: DomainResult<AppVersionPolicy>
        do {
            result = try await policies.policy()
        } catch {
            return false
        }
        // 서버를 순차 배포하는 동안에는 인스턴스마다 정책이 다를 수 있어 426보다 앞선 응답으로 필수 화면을 걷지 않습니다.
        guard !requiredWhileReading else { return true }
        // 네트워크 오류, 404, 5xx와 해석 실패는 지금 안내를 그대로 둡니다. 426으로 띄운 화면도 남습니다.
        guard case .success(let policy) = result else { return true }
        storeURL = policy.storeURL
        guard let currentVersion else {
            if case .required = prompt { prompt = .required(storeURL: policy.storeURL) }
            return true
        }
        prompt = prompt(for: policy, current: currentVersion)
        return true
    }

    /// 요청 계층의 426을 앱 수명 동안 받습니다.
    public func observeUpdateRequired() async {
        for await _ in updateRequired {
            if isChecking { requiredWhileReading = true }
            if case .required = prompt { continue }
            prompt = .required(storeURL: storeURL)
            // 정책을 읽지 못했거나 그 뒤 최소 버전이 생겼으면 스토어 링크를 받으려고 다시 읽습니다.
            // 이미 읽는 중이면 그 읽기가 끝난 뒤 한 번 더 읽으므로 기다리지 않고 다음 426을 받습니다.
            if !isChecking { await check() }
        }
    }

    /// 필수 업데이트 화면의 버튼이 할 일입니다. 링크가 없으면 진행 중인 조회를 기다린 뒤 정책을 다시 읽습니다.
    ///
    /// 화면이 걷혔거나 앞서 누른 버튼이 아직 링크를 받는 중이면 `nil`입니다.
    public func requiredUpdateAction() async -> RequiredUpdateAction? {
        guard case .required(let url) = prompt, !isResolvingLink else { return nil }
        if let url { return .openStore(url) }
        isResolvingLink = true
        defer { isResolvingLink = false }
        if isChecking { await check() }
        if case .required(nil) = prompt { await check() }
        return switch prompt {
        case .required(let url?): .openStore(url)
        case .required(nil): .storeUnavailable
        case .recommended, nil: nil
        }
    }

    /// 권장 안내를 닫습니다. "나중에"와 "업데이트" 모두 닫은 것으로 기록합니다.
    public func closeRecommendation() {
        guard case .recommended(let version, _) = prompt else { return }
        dismissals.record(AppUpdateDismissal(version: version, dismissedAt: clock.now()))
        prompt = nil
    }

    private func prompt(for policy: AppVersionPolicy, current: AppVersion) -> AppUpdatePrompt? {
        if let minimum = policy.minimumVersion, current < minimum {
            return .required(storeURL: policy.storeURL)
        }
        // 링크가 없으면 업데이트할 길이 없어 닫을 수 있는 안내는 띄우지 않습니다.
        guard let recommended = policy.recommendedVersion, current < recommended, let url = policy.storeURL,
            !isDismissed(recommended)
        else { return nil }
        return .recommended(version: recommended, storeURL: url)
    }

    /// 같은 권장 버전을 24시간 안에 닫았는지입니다. 권장 버전이 바뀌면 새 안내로 봅니다.
    /// 기기 시각을 뒤로 돌려 닫은 시각이 미래가 되면 다시 띄웁니다.
    private func isDismissed(_ version: AppVersion) -> Bool {
        guard let last = dismissals.lastDismissal(), last.version == version else { return false }
        let elapsed = clock.now().timeIntervalSince(last.dismissedAt)
        return elapsed >= 0 && elapsed < Self.dismissalInterval
    }
}
