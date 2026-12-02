import SwiftUI

extension View {
    /// `url`이 있으면 전체 화면 이미지 뷰어를 띄웁니다. 열린 URL과 닫기는 쓰는 화면이 소유합니다.
    ///
    /// 열린 URL은 장면 복원에 저장하지 않으므로 프로세스가 끝나면 뷰어는 다시 열리지 않습니다.
    public func manyakImageViewer(url: URL?, onClose: @escaping () -> Void) -> some View {
        fullScreenCover(
            item: Binding(
                get: { url.map(ViewerItem.init) },
                set: { if $0 == nil { onClose() } }
            )
        ) { item in
            ManyakImageViewer(url: item.url, onClose: onClose)
        }
    }
}

private struct ViewerItem: Identifiable {
    let url: URL
    var id: URL { url }
}

/// 전체 화면 이미지 뷰어입니다. 원본 비율로 맞춰 그리고 확대와 이동은 뷰어가 소유합니다.
///
/// 핀치로 1배에서 5배, 이동, 그림 위 두 번 탭으로 2.5배 전환입니다. 닫기 버튼과 그림 밖 배경 탭으로 닫고
/// 그림 위 탭으로는 닫지 않습니다. 배경 탭은 떼는 즉시 닫고 두 번째 탭 대기는 그림 위 탭에만 둡니다.
struct ManyakImageViewer: View {
    @Environment(\.manyakTheme) private var theme
    @State private var zoom = ImageViewerZoom()
    @State private var pinchStartScale: CGFloat?
    @State private var lastDrag: CGSize = .zero

    let url: URL
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            theme.colors.imageViewerScrim
                .ignoresSafeArea()
            GeometryReader { geometry in
                ManyakRemoteImage(url: url, contentMode: .fit) { size in
                    zoom.imageSize = size
                }
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(width: geometry.size.width, height: geometry.size.height)
                // 판정은 변환하기 전 좌표에서 하므로 제스처는 변환하지 않은 자리에 둡니다.
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture().onEnded { value in
                        if zoom.tap(at: value.location, time: .now) == .close {
                            onClose()
                        }
                    }
                )
                .simultaneousGesture(magnify)
                .simultaneousGesture(pan)
                .onAppear { zoom.viewport = geometry.size }
                .onChange(of: geometry.size) { _, size in zoom.viewport = size }
            }
            .ignoresSafeArea()
            ManyakIconButton(
                .close,
                accessibilityName: String(localized: "image_viewer_close", bundle: .module),
                // 사진 위에 떠 있는 닫기라 시스템 막대 버튼처럼 크기를 고정합니다.
                scaledLike: nil,
                tint: \.textInverse,
                action: onClose
            )
            .padding(theme.spacing.compact)
        }
        .accessibilityAction(.escape, onClose)
        // 상태 바 글자를 밝게 합니다. 뷰어의 색 토큰은 두 모양에서 같은 값입니다.
        .preferredColorScheme(.dark)
        .presentationBackground(.clear)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStartScale ?? zoom.scale
                pinchStartScale = start
                zoom.setScale(start * value.magnification)
            }
            .onEnded { _ in pinchStartScale = nil }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                zoom.pan(
                    by: CGSize(
                        width: value.translation.width - lastDrag.width,
                        height: value.translation.height - lastDrag.height
                    )
                )
                lastDrag = value.translation
            }
            .onEnded { _ in lastDrag = .zero }
    }
}

/// 뷰어의 확대와 이동, 탭 판정입니다. 그림은 뷰포트 가운데를 기준으로 확대한 뒤 이동해 그립니다.
struct ImageViewerZoom: Equatable {
    enum TapResult: Equatable {
        case close
        case zoomToggled
        case none
    }

    static let minimumScale: CGFloat = 1
    static let maximumScale: CGFloat = 5
    static let doubleTapScale: CGFloat = 2.5
    static let doubleTapInterval: Duration = .milliseconds(300)

    var viewport: CGSize = .zero {
        didSet { offset = clamped(offset) }
    }
    /// 불러온 그림의 원본 크기입니다. 모르면 그림이 없는 것으로 봅니다.
    var imageSize: CGSize? {
        didSet { offset = clamped(offset) }
    }
    private(set) var scale: CGFloat = minimumScale
    private(set) var offset: CGSize = .zero
    private var pendingImageTap: ContinuousClock.Instant?

    /// 탭 하나를 판정합니다. 그림 밖이면 바로 닫고, 그림 위 탭이 대기 시간 안에 두 번 오면 확대를 바꿉니다.
    mutating func tap(at location: CGPoint, time: ContinuousClock.Instant) -> TapResult {
        guard isOnImage(location) else {
            pendingImageTap = nil
            return .close
        }
        if let pending = pendingImageTap, time - pending <= Self.doubleTapInterval {
            pendingImageTap = nil
            toggle(at: location)
            return .zoomToggled
        }
        pendingImageTap = time
        return .none
    }

    mutating func setScale(_ value: CGFloat) {
        scale = min(max(value, Self.minimumScale), Self.maximumScale)
        offset = clamped(offset)
    }

    mutating func pan(by delta: CGSize) {
        offset = clamped(CGSize(width: offset.width + delta.width, height: offset.height + delta.height))
    }

    /// 그린 변환을 되돌려 확대 전 좌표로 옮긴 뒤 맞춘 그림 영역과 비교합니다. 여백은 그림이 아닙니다.
    func isOnImage(_ location: CGPoint) -> Bool {
        guard let fitted = fittedSize else { return false }
        let center = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        let untransformed = CGPoint(
            x: center.x + (location.x - center.x - offset.width) / scale,
            y: center.y + (location.y - center.y - offset.height) / scale
        )
        let frame = CGRect(
            x: center.x - fitted.width / 2,
            y: center.y - fitted.height / 2,
            width: fitted.width,
            height: fitted.height
        )
        return frame.contains(untransformed)
    }

    /// 뷰포트에 원본 비율로 맞춘 그림 크기입니다.
    private var fittedSize: CGSize? {
        guard let imageSize, imageSize.width > 0, imageSize.height > 0, viewport.width > 0, viewport.height > 0
        else { return nil }
        let fit = min(viewport.width / imageSize.width, viewport.height / imageSize.height)
        return CGSize(width: imageSize.width * fit, height: imageSize.height * fit)
    }

    private mutating func toggle(at location: CGPoint) {
        if scale > Self.minimumScale {
            scale = Self.minimumScale
            offset = .zero
        } else {
            scale = Self.doubleTapScale
            // 누른 지점이 확대 뒤에도 같은 자리에 오도록 그만큼 밀어 둡니다.
            let factor = Self.doubleTapScale - 1
            offset = clamped(
                CGSize(
                    width: (viewport.width / 2 - location.x) * factor,
                    height: (viewport.height / 2 - location.y) * factor
                )
            )
        }
    }

    /// 확대한 그림의 가장자리가 뷰포트 안으로 들어오지 않는 범위로 이동을 제한합니다. 그림이 뷰포트보다 작은
    /// 축은 움직이지 않고, 원본 크기를 모르면 이동하지 않습니다.
    private func clamped(_ candidate: CGSize) -> CGSize {
        guard let fitted = fittedSize else { return .zero }
        let maxX = max(0, (fitted.width * scale - viewport.width) / 2)
        let maxY = max(0, (fitted.height * scale - viewport.height) / 2)
        return CGSize(
            width: min(max(candidate.width, -maxX), maxX),
            height: min(max(candidate.height, -maxY), maxY)
        )
    }
}
