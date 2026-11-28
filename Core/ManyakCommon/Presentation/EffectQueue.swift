/// Store의 Effect 보관 대기열입니다.
///
/// 화면이 꺼낼 때만 대기열에서 빼므로 수집 스트림에 넣었지만 아직 꺼내지 않은 Effect가 따로 생기지 않습니다.
/// 수집마다 세대 번호가 붙은 새 스트림을 주고, 새 수집이 시작되면 이전 세대의 스트림은 끝납니다.
@MainActor
final class EffectQueue<Effect: Sendable> {
    private var pending: [Effect] = []
    private var generation: UInt64 = 0
    private var waiter: (generation: UInt64, continuation: CheckedContinuation<Effect?, Never>)?

    var hasWaiter: Bool {
        waiter != nil
    }

    func push(_ effect: Effect) {
        if let waiter {
            self.waiter = nil
            waiter.continuation.resume(returning: effect)
        } else {
            pending.append(effect)
        }
    }

    func makeStream() -> AsyncStream<Effect> {
        generation &+= 1
        let current = generation
        endWaiter()
        return AsyncStream(
            unfolding: { [weak self] in
                await self?.next(for: current)
            },
            onCancel: { [weak self] in
                // 취소 처리기는 취소한 쪽의 스레드에서 불리므로 메인 액터로 옮겨 대기를 끝냅니다.
                Task { @MainActor in self?.endWaiter(for: current) }
            }
        )
    }

    func finish() {
        generation &+= 1
        endWaiter()
        pending.removeAll()
    }

    private func next(for streamGeneration: UInt64) async -> Effect? {
        guard isCurrent(streamGeneration) else { return nil }
        if !pending.isEmpty {
            return pending.removeFirst()
        }
        let effect = await withCheckedContinuation { continuation in
            waiter = (streamGeneration, continuation)
        }
        guard let effect else { return nil }
        // 깨어나기 전에 수집이 취소되거나 새 수집이 시작됐으면 화면은 이 Effect를 받지 못했습니다.
        guard isCurrent(streamGeneration) else {
            pending.insert(effect, at: 0)
            // 그사이 새 수집이 기다리기 시작했으면 되돌린 Effect부터 넘겨 순서를 지킵니다.
            if let waiter {
                self.waiter = nil
                waiter.continuation.resume(returning: pending.removeFirst())
            }
            return nil
        }
        return effect
    }

    private func isCurrent(_ streamGeneration: UInt64) -> Bool {
        streamGeneration == generation && !Task.isCancelled
    }

    private func endWaiter(for streamGeneration: UInt64? = nil) {
        guard let waiter, streamGeneration == nil || waiter.generation == streamGeneration else { return }
        self.waiter = nil
        waiter.continuation.resume(returning: nil)
    }
}
