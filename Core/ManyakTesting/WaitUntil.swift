/// 비동기로 처리되는 결과를 기다립니다. 조건이 제한 시간 안에 참이 되면 `true`를 돌려줍니다.
///
/// Store의 Intent와 Event는 통로를 거쳐 처리되므로 `send` 직후에는 `state`가 아직 바뀌지 않았을 수 있습니다.
public func waitUntil(
    timeout: Duration = .seconds(5),
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        do {
            try await Task.sleep(for: .milliseconds(1))
        } catch {
            return false
        }
    }
    return true
}
