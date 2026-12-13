import SwiftUI

extension View {
    /// `url`이 있으면 전체 화면 이미지 뷰어를 띄웁니다. 열린 URL과 닫기는 쓰는 화면이 소유합니다.
    ///
    /// 안쪽에서 `manyakImageViewerSource()`를 붙인 버튼을 눌러 열면 뷰어가 그 자리에서 커지며 열리고 닫힐 때 그 자리로
    /// 줄어듭니다. 열린 URL은 장면 복원에 저장하지 않으므로 프로세스가 끝나면 뷰어는 다시 열리지 않습니다.
    public func manyakImageViewer(url: URL?, onClose: @escaping () -> Void) -> some View {
        modifier(ImageViewerPresenter(url: url, onClose: onClose))
    }

    /// 누르면 이미지 뷰어를 여는 버튼에 붙입니다. 이 버튼을 눌러 연 뷰어가 이 자리에서 열립니다.
    public func manyakImageViewerSource() -> some View {
        modifier(ImageViewerSource())
    }
}

/// 뷰어를 띄우는 화면이 안쪽 출발 자리에 넘기는 값입니다.
private struct ImageViewerSourceContext {
    let namespace: Namespace.ID
    let activate: (UUID) -> Void
}

extension EnvironmentValues {
    @Entry fileprivate var imageViewerSource: ImageViewerSourceContext?
}

private struct ImageViewerPresenter: ViewModifier {
    @Namespace private var namespace
    /// 마지막으로 누른 출발 자리입니다. 같은 그림이 한 화면에 여럿이어도 누른 자리에서 열도록 자리마다 따로 셉니다.
    @State private var activeSource: UUID?

    let url: URL?
    let onClose: () -> Void

    func body(content: Content) -> some View {
        content
            .environment(\.imageViewerSource, ImageViewerSourceContext(namespace: namespace) { activeSource = $0 })
            .fullScreenCover(
                item: Binding(
                    get: { url.map(ViewerItem.init) },
                    set: { if $0 == nil { onClose() } }
                ),
                onDismiss: { activeSource = nil },
                content: { item in
                    ManyakImageViewer(url: item.url, onClose: onClose)
                        // 닫힐 때 누른 자리로 줄어듭니다. 누른 자리를 모르면(VoiceOver로 연 경우 등) 시스템 기본 확대로 엽니다.
                        .navigationTransition(.zoom(sourceID: activeSource, in: namespace))
                }
            )
    }
}

private struct ImageViewerSource: ViewModifier {
    @Environment(\.imageViewerSource) private var context
    @State private var id = UUID()

    func body(content: Content) -> some View {
        if let context {
            content
                .matchedTransitionSource(id: Optional(id), in: context.namespace)
                // 버튼 동작과 함께 받아 뷰어가 뜨기 전에 출발 자리를 정합니다.
                .simultaneousGesture(TapGesture().onEnded { context.activate(id) })
        } else {
            content
        }
    }
}

private struct ViewerItem: Identifiable {
    let url: URL
    var id: URL { url }
}

/// 전체 화면 이미지 뷰어입니다. 원본 비율로 맞춰 그리고 확대와 이동은 뷰어가 소유합니다.
///
/// 핀치로 1배에서 5배, 이동, 그림 위 두 번 탭으로 2.5배 전환입니다. 닫기 버튼, 그림 밖 배경 탭, 확대하지 않은 그림을
/// 아래로 끌기로 닫고 그림 위 탭으로는 닫지 않습니다. 배경 탭은 떼는 즉시 닫고 두 번째 탭 대기는 그림 위 탭에만 둡니다.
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
                .opacity(1 - zoom.dismissProgress)
                .ignoresSafeArea()
            GeometryReader { geometry in
                ManyakRemoteImage(url: url, contentMode: .fit) { size in
                    zoom.imageSize = size
                }
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .offset(y: zoom.dismissDrag)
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
            .opacity(1 - zoom.dismissProgress)
        }
        .accessibilityAction(.escape, onClose)
        // 뷰어 안에서만 어두운 모양으로 그립니다. `preferredColorScheme`은 표시 컨트롤러 전체의 모양을 바꿔 닫히는 동안과
        // 바로 이어 뜨는 시트까지 어두운 모양이 남았습니다. 상태 바는 시스템이 아래 내용의 밝기에 맞춥니다.
        .environment(\.colorScheme, .dark)
        .presentationBackground(.clear)
        // 확대한 채 손가락을 모으면 zoom 전환의 핀치로 닫기가 먼저 잡혀 그림 대신 뷰어 전체가 줄어듭니다. 확대한 동안에만
        // 시스템 닫기를 막아 핀치를 그림 축소로 받고, 원래 크기에서는 핀치로 닫기를 그대로 둡니다.
        .interactiveDismissDisabled(zoom.isZoomed)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStartScale ?? zoom.scale
                pinchStartScale = start
                zoom.setScale(start * value.magnification)
            }
            .onEnded { _ in
                pinchStartScale = nil
                withAnimation(theme.motion.expand) { zoom.endPinch() }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                defer { lastDrag = value.translation }
                // 핀치 중의 끌기는 확대가 맡습니다.
                guard pinchStartScale == nil else { return }
                zoom.pan(
                    by: CGSize(
                        width: value.translation.width - lastDrag.width,
                        height: value.translation.height - lastDrag.height
                    )
                )
            }
            .onEnded { value in
                lastDrag = .zero
                var ended = zoom
                if ended.endDrag(predictedTranslation: value.predictedEndTranslation.height) {
                    onClose()
                } else {
                    withAnimation(theme.motion.expand) { zoom = ended }
                }
            }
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
    /// 손을 뗀 뒤 멈출 자리가 화면 높이의 이 비율보다 아래면 닫습니다.
    static let dismissDistanceRatio: CGFloat = 0.2
    /// 핀치를 끝낸 배율이 이보다 작으면 1배로 맞춥니다. 1배로 되돌리려다 조금 넘겨 손을 떼면 눈으로는 원래 크기인데
    /// 확대 상태로 남아 끌어서 닫기와 핀치로 닫기가 막혔습니다.
    static let minimumScaleSnapLimit: CGFloat = 1.05

    var viewport: CGSize = .zero {
        didSet { offset = clamped(offset) }
    }
    /// 불러온 그림의 원본 크기입니다. 모르면 그림이 없는 것으로 봅니다.
    var imageSize: CGSize? {
        didSet { offset = clamped(offset) }
    }
    private(set) var scale: CGFloat = minimumScale
    private(set) var offset: CGSize = .zero
    var isZoomed: Bool { scale > Self.minimumScale }
    /// 확대하지 않은 그림을 세로로 끈 거리입니다. 그만큼 그림을 옮기고 바탕을 옅게 합니다.
    private(set) var dismissDrag: CGFloat = 0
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
        // 핀치 중에는 끌어서 닫지 않습니다. 손가락이 함께 흘러 쌓인 닫기 끌기를 버립니다.
        dismissDrag = 0
    }

    /// 핀치를 마칩니다. 1배에 아주 가까우면 1배로 맞춥니다.
    mutating func endPinch() {
        if scale < Self.minimumScaleSnapLimit {
            setScale(Self.minimumScale)
        }
    }

    /// 확대한 동안에는 그림을 옮기고, 확대하지 않았으면 닫으려고 끄는 것으로 봅니다.
    mutating func pan(by delta: CGSize) {
        if isZoomed {
            offset = clamped(CGSize(width: offset.width + delta.width, height: offset.height + delta.height))
        } else {
            dismissDrag += delta.height
        }
    }

    /// 끌기를 마칩니다. 손을 뗀 뒤 멈출 자리가 아래로 화면 높이의 일정 비율을 넘으면 닫으라고 `true`를 돌려주고,
    /// 아니면 끈 거리를 되돌립니다.
    mutating func endDrag(predictedTranslation: CGFloat) -> Bool {
        if !isZoomed, dismissDrag != 0,
            predictedTranslation > viewport.height * Self.dismissDistanceRatio
        {
            return true
        }
        dismissDrag = 0
        return false
    }

    /// 끈 거리에 따라 0에서 1로 바뀌는 닫힘 정도입니다. 화면 높이의 절반을 끌면 바탕이 다 사라집니다.
    var dismissProgress: CGFloat {
        guard viewport.height > 0 else { return 0 }
        return min(1, abs(dismissDrag) / (viewport.height / 2))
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
        if isZoomed {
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
