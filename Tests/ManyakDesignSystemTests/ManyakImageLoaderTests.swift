import Foundation
import ManyakTesting
import Synchronization
import Testing
import UIKit

@testable import ManyakDesignSystem

@Suite("원격 이미지 캐시")
struct ManyakImageLoaderTests {
    private static let pngData: Data = {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3))
        return renderer.pngData { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
        }
    }()

    @Test("캐시를 비우면 메모리와 디스크 모두에서 지워 다음 표시에 다시 받는다")
    func removingCachesFetchesAgain() async throws {
        let stub = HTTPStub { _ in
            HTTPStub.Response(headers: ["Content-Type": "image/png"], body: Self.pngData)
        }
        let name = "test-\(UUID().uuidString)"
        // 같은 디스크 캐시를 쓰고 메모리 캐시는 비어 있는 로더입니다. 디스크에 남은 것만 다시 받지 않습니다.
        func makeLoader() -> ManyakImageLoader {
            ManyakImageLoader(cacheName: name, sessionConfiguration: stub.makeConfiguration())
        }
        let loader = makeLoader()
        defer {
            if let path = loader.dataCache?.path {
                try? FileManager.default.removeItem(at: path)
            }
        }
        let url = try #require(URL(string: "https://cdn.manyak.app/characters/generated/a.png"))

        _ = try await loader.pipeline.image(for: url)
        _ = try await loader.pipeline.image(for: url)
        await loader.dataCache?.flush()
        _ = try await makeLoader().pipeline.image(for: url)
        #expect(stub.requests.count == 1)

        await loader.removeAllCachedImages()

        _ = try await makeLoader().pipeline.image(for: url)
        #expect(stub.requests.count == 2)
        _ = try await loader.pipeline.image(for: url)
        #expect(stub.requests.count == 3)
    }

    @Test("비우는 동안 진행 중이던 요청은 응답이 와도 캐시에 남지 않는다")
    func inFlightRequestIsNotCachedAfterRemoval() async throws {
        let (release, releaseInput) = AsyncStream<Void>.makeStream()
        let holdsFirst = HoldFirstRequest()
        let stub = HTTPStub { _ in
            if holdsFirst.isFirst() {
                for await _ in release { break }
            }
            return HTTPStub.Response(headers: ["Content-Type": "image/png"], body: Self.pngData)
        }
        let name = "test-\(UUID().uuidString)"
        func makeLoader() -> ManyakImageLoader {
            ManyakImageLoader(cacheName: name, sessionConfiguration: stub.makeConfiguration())
        }
        let loader = makeLoader()
        defer {
            if let path = loader.dataCache?.path {
                try? FileManager.default.removeItem(at: path)
            }
        }
        let url = try #require(URL(string: "https://cdn.manyak.app/characters/generated/a.png"))
        let pipeline = loader.pipeline
        let inFlight = Task { try? await pipeline.image(for: url) }
        #expect(await waitUntil { stub.requests.count == 1 })

        await loader.removeAllCachedImages()
        releaseInput.finish()
        _ = await inFlight.value
        await loader.dataCache?.flush()

        _ = try await makeLoader().pipeline.image(for: url)
        #expect(stub.requests.count == 2)
    }
}

/// 첫 요청만 응답을 늦추는 표시입니다.
private final class HoldFirstRequest: Sendable {
    private let count = Mutex(0)

    func isFirst() -> Bool {
        count.withLock { count in
            count += 1
            return count == 1
        }
    }
}
