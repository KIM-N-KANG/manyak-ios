import NukeUI
import SwiftUI

/// 원격 이미지 하나입니다. 불러오는 동안과 실패하면 아무것도 그리지 않으므로 바탕과 자리는 쓰는 쪽이 정합니다.
///
/// 화면은 `AsyncImage`나 직접 만든 로더 대신 이 컴포넌트를 씁니다.
public struct ManyakRemoteImage: View {
    @Environment(\.manyakImageLoader) private var loader

    private let url: URL?
    private let contentMode: ContentMode
    private let onLoad: (@MainActor (CGSize) -> Void)?
    private let onFailure: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - onLoad: 불러온 그림의 원본 크기(pt)를 받습니다. 메모리 캐시에서 바로 그린 경우에도 부릅니다.
    ///   - onFailure: 불러오지 못했을 때 부릅니다.
    public init(
        url: URL?,
        contentMode: ContentMode = .fill,
        onLoad: (@MainActor (CGSize) -> Void)? = nil,
        onFailure: (@MainActor () -> Void)? = nil
    ) {
        self.url = url
        self.contentMode = contentMode
        self.onLoad = onLoad
        self.onFailure = onFailure
    }

    public var body: some View {
        if let loader {
            LazyImage(url: url) { state in
                if let image = state.image {
                    image
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                } else {
                    Color.clear
                }
            }
            .pipeline(loader.pipeline)
            .onCompletion { [onLoad, onFailure] result in
                switch result {
                case .success(let response):
                    onLoad?(response.image.size)
                case .failure:
                    onFailure?()
                }
            }
            // 그림의 의미는 쓰는 쪽이 이름으로 붙입니다.
            .accessibilityHidden(true)
        } else {
            Color.clear
                .onAppear { assertionFailure("앱 루트에 manyakImageLoader(_:)가 없습니다.") }
        }
    }
}
