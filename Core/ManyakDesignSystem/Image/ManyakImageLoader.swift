import Foundation
import Nuke
import SwiftUI
import Synchronization

/// 앱 전체가 함께 쓰는 원격 이미지 로더입니다. 메모리와 디스크 캐시를 한 벌만 둡니다.
///
/// 앱 조립 객체가 한 번 만들어 앱 루트에 `manyakImageLoader(_:)`로 내리고, 로그아웃 정리에서
/// `removeAllCachedImages()`를 부릅니다. Nuke 타입은 이 타깃 밖으로 공개하지 않습니다.
public final class ManyakImageLoader: Sendable {
    let dataCache: DataCache?
    private let current: Mutex<ImagePipeline>

    /// 화면이 지금 쓰는 파이프라인입니다. 캐시를 비우면 같은 설정의 새 파이프라인으로 바뀝니다.
    var pipeline: ImagePipeline {
        current.withLock { $0 }
    }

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
        self.current = Mutex(ImagePipeline(configuration: configuration))
        self.dataCache = dataCache
    }

    /// 진행 중인 요청을 끊고 메모리와 디스크 캐시를 모두 비운 뒤 디스크에서 지워질 때까지 기다립니다.
    ///
    /// 로그아웃 정리 동안 아직 떠 있는 회원 화면의 요청이 끝나 이전 회원의 이미지를 캐시에 다시 쓰지 않게
    /// 지금 파이프라인을 무효로 하고 같은 설정의 새 파이프라인으로 바꿉니다.
    public func removeAllCachedImages() async {
        let previous = current.withLock { current in
            let previous = current
            current = ImagePipeline(configuration: previous.configuration)
            return previous
        }
        previous.invalidate()
        // invalidate()는 파이프라인 액터에서 요청을 끊으므로 그 뒤에 지웁니다.
        await Task { @ImagePipelineActor in }.value
        previous.cache.removeAll()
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
