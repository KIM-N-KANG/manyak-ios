import SwiftUI

/// 본문 속 인물과 장면 이미지입니다. 4:3 자리에 잘라내지 않고 맞춰 그립니다.
///
/// 허용하지 않은 주소이거나 불러오지 못하면 자리째로 사라집니다. 빈 상자를 남기면 읽는 흐름을 끊습니다.
/// 누르면 검사를 통과한 URL을 넘기고, 뷰어를 여는 것은 쓰는 화면이 합니다.
public struct ManyakCharacterImage: View {
    /// 인물과 장면 이미지의 가로세로 비율
    private static let aspectRatio: CGFloat = 4 / 3

    @Environment(\.manyakTheme) private var theme
    @State private var failedURL: URL?

    private let name: String?
    private let url: URL?
    private let onOpen: (URL) -> Void

    /// - Parameters:
    ///   - name: 인물 이름입니다. 장면 이미지는 `nil`입니다.
    ///   - imageURL: 본문 마커의 주소 문자열입니다. 그리기 전에 허용 주소인지 다시 검사합니다.
    public init(name: String?, imageURL: String, onOpen: @escaping (URL) -> Void) {
        self.name = name
        self.url = ManyakImageURL.characterImage(imageURL)
        self.onOpen = onOpen
    }

    public var body: some View {
        if let url, failedURL != url {
            Button {
                onOpen(url)
            } label: {
                ManyakRemoteImage(url: url, contentMode: .fit, onFailure: { failedURL = url })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.colors.backgroundNeutral)
                    .clipShape(theme.shapes.overlay)
                    .overlay {
                        theme.shapes.overlay.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                    }
                    .aspectRatio(Self.aspectRatio, contentMode: .fit)
                    .manyakImageViewerSource(url)
            }
            .buttonStyle(.manyakPressable(theme.shapes.overlay))
            .accessibilityLabel(openName)
        }
    }

    /// 인물 이미지를 크게 보는 조작의 이름입니다. 인물 카드처럼 이 컴포넌트 밖에서 그린 인물 이미지도 같은 이름을 씁니다.
    public static func openLabel(name: String) -> String {
        String(format: String(localized: "character_image_open", bundle: .module), name)
    }

    private var openName: String {
        if let name {
            Self.openLabel(name: name)
        } else {
            String(localized: "scene_image_open", bundle: .module)
        }
    }
}
