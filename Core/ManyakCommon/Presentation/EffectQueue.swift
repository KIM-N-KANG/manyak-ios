/// Store의 Effect 보관 대기열입니다.
///
/// 화면이 꺼낼 때만 대기열에서 빼므로 수집 스트림에 넣었지만 아직 꺼내지 않은 Effect가 따로 생기지 않습니다.
/// 수집마다 세대 번호가 붙은 새 스트림을 주고, 새 수집이 시작되면 이전 세대의 스트림은 끝납니다.
@MainActor
final class EffectQueue<Effect: Sendable> {
    private var pending: [Effect] = []
    private var generation: UInt64 = 0
    private var waiter: (generation: UInt64, continuation: CheckedContinuation<Effect?, Never>)?
    /// 기다리던 수집에 넘겼지만 그 수집이 아직 깨어나 받지 않은 Effect입니다.
    ///
    /// 대기자는 대기열이 비었을 때만 생기므로 이 Effect는 대기열의 어떤 Effect보다 먼저 들어온 것입니다.
    private var handedOff: (generation: UInt64, effect: Effect)?

    var hasWaiter: Bool {
        waiter != nil
    }

    func push(_ effect: Effect) {
        if let waiter {
            self.waiter = nil
            handedOff = (waiter.generation, effect)
            waiter.continuation.resume(returning: effect)
        } else {
            pending.append(effect)
        }
    }

    func makeStream() -> AsyncStream<Effect> {
        generation &+= 1
        let current = generation
        endWaiter()
        // 이전 수집이 깨어나기 전에 새 수집이 대기열의 다음 Effect를 꺼내면 순서가 뒤집히므로
        // 깨어날 때가 아니라 새 수집을 시작하는 지금 넘긴 Effect를 대기열 앞에 되돌립니다.
        if let handedOff {
            self.handedOff = nil
            pending.insert(handedOff.effect, at: 0)
        }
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
        handedOff = nil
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
        // 새 수집이 시작돼 넘긴 Effect를 이미 되돌렸으면 이 수집은 그 Effect를 받지 않습니다.
        guard let effect, handedOff?.generation == streamGeneration else { return nil }
        handedOff = nil
        // 깨어나기 전에 수집이 취소됐으면 화면은 이 Effect를 받지 못했으므로 다음 수집이 가장 먼저 받게 둡니다.
        guard isCurrent(streamGeneration) else {
            pending.insert(effect, at: 0)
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
