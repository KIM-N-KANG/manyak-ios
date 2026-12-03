import ManyakDesignSystem
import SwiftUI

/// 이미지 자르기 덮개입니다. 검은 판 위 고정 비율 창(표지 3:4, 인물 4:3)에 이미지를 끌어 옮기고 핀치나 슬라이더로
/// 확대해 맞춥니다. 창 밖은 어둡게 덮고, 창 안이 비지 않도록 이동과 확대를 이미지 안으로 제한합니다.
struct GeneralImageCropView: View {
    @Environment(\.manyakTheme) private var theme
    let request: GeneralCropRequest
    let onApply: (CGRect) -> Void
    let onCancel: () -> Void

    @State private var zoom = 1.0
    @State private var center: CGPoint
    @State private var dragStart: CGPoint?
    @State private var zoomStart: Double?

    init(request: GeneralCropRequest, onApply: @escaping (CGRect) -> Void, onCancel: @escaping () -> Void) {
        self.request = request
        self.onApply = onApply
        self.onCancel = onCancel
        let size = request.source.pixelSize
        _center = State(initialValue: CGPoint(x: size.width / 2, y: size.height / 2))
    }

    private var ratio: Double { request.source.kind.ratio }
    private var imageSize: CGSize { request.source.pixelSize }

    var body: some View {
        NavigationStack {
            VStack(spacing: theme.spacing.section) {
                GeometryReader { geometry in
                    board(in: geometry.size)
                }
                zoomSlider
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.bottom, theme.spacing.gutter)
            }
            .background(theme.colors.imageViewerScrim)
            .navigationTitle(CreateText.text("general_image_crop_title"))
            .navigationBarTitleDisplayMode(.inline)
            // 하위 화면 헤더처럼 제목을 닫기 버튼 옆 왼쪽에 둡니다. 첫 화면이라 이 역할이 그리는 빈 뒤로 버튼은 숨깁니다.
            .toolbarRole(.editor)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ManyakToolbarButton(
                        .close,
                        accessibilityName: CreateText.text("general_image_close"),
                        action: onCancel
                    )
                }
                ToolbarItem(placement: .confirmationAction) {
                    ManyakToolbarTextButton(CreateText.text("general_image_crop_apply")) {
                        onApply(cropRect)
                    }
                }
            }
        }
        // 사진을 다루는 검은 판이라 앱 모양 설정과 관계없이 어두운 모양으로 둡니다.
        .environment(\.colorScheme, .dark)
    }

    private var cropRect: CGRect {
        GeneralCropGeometry.cropRect(image: imageSize, ratio: ratio, zoom: zoom, center: center)
    }

    /// 창은 판 안에 여백을 두고 가장 크게 둡니다. 창 한 점이 이미지 몇 픽셀인지로 이미지를 그립니다.
    private func board(in size: CGSize) -> some View {
        let available = CGSize(
            width: max(size.width - theme.spacing.gutter * 2, 1),
            height: max(size.height - theme.spacing.gutter * 2, 1)
        )
        let windowWidth = min(available.width, available.height * ratio)
        let window = CGSize(width: windowWidth, height: windowWidth / ratio)
        let rect = cropRect
        let scale = window.width / rect.width
        let boardCenter = CGPoint(x: size.width / 2, y: size.height / 2)
        let windowFrame = CGRect(
            x: boardCenter.x - window.width / 2,
            y: boardCenter.y - window.height / 2,
            width: window.width,
            height: window.height
        )
        return ZStack {
            Image(decorative: request.source.image, scale: 1)
                .resizable()
                .frame(width: imageSize.width * scale, height: imageSize.height * scale)
                .position(
                    x: boardCenter.x + (imageSize.width / 2 - rect.midX) * scale,
                    y: boardCenter.y + (imageSize.height / 2 - rect.midY) * scale
                )
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(windowFrame)
            }
            .fill(theme.colors.backgroundOnImageDark, style: FillStyle(eoFill: true))
            Rectangle()
                .strokeBorder(theme.colors.textOnImage, lineWidth: theme.sizes.borderWidth)
                .frame(width: window.width, height: window.height)
                .position(boardCenter)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(drag(scale: scale).simultaneously(with: magnify))
        .accessibilityElement()
        .accessibilityLabel(CreateText.text("general_image_crop_preview"))
        .accessibilityAddTraits(.isImage)
    }

    private func drag(scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = dragStart ?? cropRect.center
                dragStart = start
                setCenter(
                    CGPoint(
                        x: start.x - value.translation.width / scale,
                        y: start.y - value.translation.height / scale
                    )
                )
            }
            .onEnded { _ in dragStart = nil }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? zoom
                zoomStart = start
                setZoom(start * value.magnification)
            }
            .onEnded { _ in zoomStart = nil }
    }

    private var zoomSlider: some View {
        HStack(spacing: theme.spacing.compact) {
            Text(CreateText.text("general_image_zoom"))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textOnImage)
                .accessibilityHidden(true)
            Slider(value: Binding(get: { zoom }, set: setZoom), in: 1...GeneralCropGeometry.maxZoom)
                .tint(theme.colors.textOnImage)
                .accessibilityLabel(CreateText.text("general_image_zoom"))
        }
    }

    private func setZoom(_ value: Double) {
        zoom = min(max(value, 1), GeneralCropGeometry.maxZoom)
        setCenter(center)
    }

    /// 창이 이미지 밖으로 나가지 않게 가운데를 맞춥니다.
    private func setCenter(_ value: CGPoint) {
        let crop = GeneralCropGeometry.cropSize(image: imageSize, ratio: ratio, zoom: zoom)
        center = GeneralCropGeometry.clampedCenter(value, image: imageSize, crop: crop)
    }
}

extension CGRect {
    fileprivate var center: CGPoint { CGPoint(x: midX, y: midY) }
}
