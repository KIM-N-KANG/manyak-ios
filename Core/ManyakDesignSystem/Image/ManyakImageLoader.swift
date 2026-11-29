import Foundation
import Nuke
import SwiftUI

/// 앱 전체가 함께 쓰는 원격 이미지 로더입니다. 메모리와 디스크 캐시를 한 벌만 둡니다.
///
/// 앱 조립 객체가 한 번 만들어 앱 루트에 `manyakImageLoader(_:)`로 내리고, 로그아웃 정리에서
/// `removeAllCachedImages()`를 부릅니다. Nuke 타입은 이 타깃 밖으로 공개하지 않습니다.
public final class ManyakImageLoader: Sendable {
    let pipeline: ImagePipeline
    let dataCache: DataCache?

    public convenience init() {
        self.init(cacheName: "app.manyak.images", sessionConfiguration: .default)
    }

    init(cacheName: String, sessionConfiguration: URLSessionConfiguration) {
        // 디스크 캐시는 Nuke의 DataCache가 맡으므로 URLCache에 같은 이미지를 한 번 더 두지 않습니다.
        sessionConfiguration.urlCache = nil
        var configuration = ImagePipeline.Configuration(dataLoader: DataLoader(configuration: sessionConfiguration))
        let dataCache = try? DataCache(name: cacheName)
        configuration.dataCache = dataCache
        // 기본값은 Nuke의 공유 메모리 캐시라 이 로더가 소유하는 캐시를 따로 둡니다.
        configuration.imageCache = ImageCache()
        self.pipeline = ImagePipeline(configuration: configuration)
        self.dataCache = dataCache
    }

    /// 메모리와 디스크 캐시를 모두 비우고 디스크에서 지워질 때까지 기다립니다.
    public func removeAllCachedImages() async {
        pipeline.cache.removeAll()
        await dataCache?.flush()
    }
}

extension EnvironmentValues {
    @Entry var manyakImageLoader: ManyakImageLoader?
}

extension View {
    /// 앱 루트에 한 번 둡니다. 이 아래의 원격 이미지 컴포넌트가 같은 로더와 캐시를 씁니다.
    public func manyakImageLoader(_ loader: ManyakImageLoader) -> some View {
        environment(\.manyakImageLoader, loader)
    }
}
