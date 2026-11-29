import Foundation
import ManyakTesting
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
}
