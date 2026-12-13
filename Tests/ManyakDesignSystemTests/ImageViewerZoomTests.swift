import CoreGraphics
import Testing

@testable import ManyakDesignSystem

@Suite("이미지 뷰어 확대와 탭 판정")
struct ImageViewerZoomTests {
    private let start = ContinuousClock.now

    /// 100x200 뷰포트에 정사각 그림을 맞추면 가운데 y 50...150만 그림입니다.
    private func squareInTallViewport() -> ImageViewerZoom {
        var zoom = ImageViewerZoom()
        zoom.viewport = CGSize(width: 100, height: 200)
        zoom.imageSize = CGSize(width: 400, height: 400)
        return zoom
    }

    @Test("맞춤 그림 밖 여백은 그림이 아니고 원본 크기를 모르면 그림이 없다")
    func letterboxIsNotTheImage() {
        var zoom = squareInTallViewport()
        #expect(zoom.isOnImage(CGPoint(x: 50, y: 100)))
        #expect(!zoom.isOnImage(CGPoint(x: 50, y: 20)))

        zoom.imageSize = nil
        #expect(!zoom.isOnImage(CGPoint(x: 50, y: 100)))
    }

    @Test("확대와 이동을 거꾸로 적용해 판정한다")
    func followsZoomAndPan() {
        var zoom = squareInTallViewport()
        #expect(!zoom.isOnImage(CGPoint(x: 50, y: 30)))
        // 1.5배면 그림은 150x150이고 y 25...175에 그려집니다.
        zoom.setScale(1.5)
        #expect(zoom.isOnImage(CGPoint(x: 50, y: 30)))
        #expect(!zoom.isOnImage(CGPoint(x: 50, y: 20)))

        zoom.pan(by: CGSize(width: 25, height: 0))
        #expect(zoom.offset == CGSize(width: 25, height: 0))
        #expect(zoom.isOnImage(CGPoint(x: 99, y: 100)))
        #expect(zoom.isOnImage(CGPoint(x: 1, y: 100)))
    }

    @Test("배경 탭은 기다리지 않고 바로 닫는다")
    func backgroundTapClosesImmediately() {
        var zoom = squareInTallViewport()
        #expect(zoom.tap(at: CGPoint(x: 50, y: 20), time: start) == .close)
    }

    @Test("불러오기 전에는 화면 어디를 눌러도 배경 탭이다")
    func tapBeforeLoadCloses() {
        var zoom = squareInTallViewport()
        zoom.imageSize = nil
        #expect(zoom.tap(at: CGPoint(x: 50, y: 100), time: start) == .close)
    }

    @Test("그림 위 한 번 탭은 닫지 않고 두 번 탭은 2.5배와 1배를 오간다")
    func doubleTapOnImageTogglesZoom() {
        var zoom = squareInTallViewport()
        let center = CGPoint(x: 50, y: 100)

        #expect(zoom.tap(at: center, time: start) == .none)
        #expect(zoom.scale == 1)
        #expect(zoom.tap(at: center, time: start + .milliseconds(200)) == .zoomToggled)
        #expect(zoom.scale == ImageViewerZoom.doubleTapScale)

        #expect(zoom.tap(at: center, time: start + .seconds(1)) == .none)
        #expect(zoom.tap(at: center, time: start + .milliseconds(1250)) == .zoomToggled)
        #expect(zoom.scale == 1)
        #expect(zoom.offset == .zero)
    }

    @Test("대기 시간이 지난 두 번째 탭은 새 첫 탭이다")
    func lateSecondTapStartsOver() {
        var zoom = squareInTallViewport()
        let center = CGPoint(x: 50, y: 100)
        #expect(zoom.tap(at: center, time: start) == .none)
        #expect(zoom.tap(at: center, time: start + .milliseconds(400)) == .none)
        #expect(zoom.scale == 1)
    }

    @Test("그림 위 첫 탭 뒤의 배경 탭은 닫는다")
    func secondTapOnBackgroundCloses() {
        var zoom = squareInTallViewport()
        #expect(zoom.tap(at: CGPoint(x: 50, y: 100), time: start) == .none)
        #expect(zoom.tap(at: CGPoint(x: 50, y: 20), time: start + .milliseconds(100)) == .close)
    }

    @Test("두 번 탭한 지점이 확대 뒤에도 같은 자리에 온다")
    func doubleTapKeepsTappedPointInPlace() {
        var zoom = squareInTallViewport()
        let point = CGPoint(x: 70, y: 110)
        _ = zoom.tap(at: point, time: start)
        _ = zoom.tap(at: point, time: start + .milliseconds(100))

        let factor = ImageViewerZoom.doubleTapScale - 1
        #expect(zoom.offset == CGSize(width: (50 - 70) * factor, height: (100 - 110) * factor))
        #expect(zoom.isOnImage(point))
    }

    @Test("확대는 1배에서 5배 사이이고 이동은 그림 가장자리가 뷰포트 안으로 들어오지 않는 범위다")
    func clampsScaleAndOffset() {
        var zoom = squareInTallViewport()
        zoom.pan(by: CGSize(width: 30, height: 30))
        #expect(zoom.offset == .zero)

        // 5배면 그림은 500x500이라 x는 200, y는 150까지만 옮길 수 있습니다.
        zoom.setScale(10)
        #expect(zoom.scale == ImageViewerZoom.maximumScale)
        zoom.pan(by: CGSize(width: 1000, height: -1000))
        #expect(zoom.offset == CGSize(width: 200, height: -150))

        zoom.setScale(0.2)
        #expect(zoom.scale == ImageViewerZoom.minimumScale)
        #expect(zoom.offset == .zero)
    }

    @Test("그림이 뷰포트보다 작은 축은 확대해도 움직이지 않고 원본 크기를 모르면 이동하지 않는다")
    func keepsImageOnScreen() {
        var zoom = ImageViewerZoom()
        zoom.viewport = CGSize(width: 400, height: 800)
        zoom.imageSize = CGSize(width: 400, height: 300)
        zoom.setScale(2)
        zoom.pan(by: CGSize(width: 1000, height: 1000))
        #expect(zoom.offset == CGSize(width: 200, height: 0))

        zoom.imageSize = nil
        #expect(zoom.offset == .zero)
    }

    @Test("확대하지 않은 그림을 아래로 충분히 끌면 닫고 덜 끌면 제자리로 돌아온다")
    func dragDownDismisses() {
        var zoom = squareInTallViewport()
        zoom.pan(by: CGSize(width: 0, height: 30))
        #expect(zoom.offset == .zero)
        #expect(zoom.dismissDrag == 30)
        #expect(zoom.dismissProgress == 0.3)
        // 화면 높이 200의 20%는 40입니다.
        let dismissed1 = zoom.endDrag(predictedTranslation: 35)
        #expect(!dismissed1)
        #expect(zoom.dismissDrag == 0)

        zoom.pan(by: CGSize(width: 0, height: 30))
        let dismissed2 = zoom.endDrag(predictedTranslation: 90)
        #expect(dismissed2)
        // 닫는 동안 그림은 끈 자리에 둡니다.
        #expect(zoom.dismissDrag == 30)
    }

    @Test("확대한 동안 끌기는 그림 이동이고 위로 던지거나 끌지 않고 떼면 닫지 않는다")
    func dragWhileZoomedOrUpwardKeepsOpen() {
        var zoom = squareInTallViewport()
        zoom.setScale(3)
        zoom.pan(by: CGSize(width: 0, height: 30))
        #expect(zoom.dismissDrag == 0)
        let dismissed3 = zoom.endDrag(predictedTranslation: 300)
        #expect(!dismissed3)

        zoom.setScale(1)
        zoom.pan(by: CGSize(width: 0, height: -30))
        let dismissed4 = zoom.endDrag(predictedTranslation: -300)
        #expect(!dismissed4)
        #expect(zoom.dismissDrag == 0)
    }

    @Test("1배에서 끌다가 핀치로 확대하거나 줄이면 쌓인 닫기 끌기를 버리고 닫지 않는다")
    func pinchDiscardsDismissDrag() {
        var zoom = squareInTallViewport()
        zoom.pan(by: CGSize(width: 0, height: 30))
        zoom.setScale(2)
        #expect(zoom.dismissDrag == 0)
        let zoomedDismissed = zoom.endDrag(predictedTranslation: 300)
        #expect(!zoomedDismissed)

        zoom.setScale(1)
        zoom.pan(by: CGSize(width: 0, height: 30))
        zoom.setScale(0.8)
        #expect(zoom.dismissDrag == 0)
        let shrunkDismissed = zoom.endDrag(predictedTranslation: 300)
        #expect(!shrunkDismissed)
    }

    @Test("1배보다 크게 확대한 동안만 확대 상태이고 1배 아래로 줄이면 1배로 돌아와 확대 상태가 아니다")
    func zoomedOnlyAboveMinimumScale() {
        var zoom = squareInTallViewport()
        #expect(!zoom.isZoomed)
        zoom.setScale(1.01)
        #expect(zoom.isZoomed)
        zoom.setScale(0.5)
        #expect(zoom.scale == ImageViewerZoom.minimumScale)
        #expect(!zoom.isZoomed)
    }

    @Test("1배를 조금 넘긴 채 핀치를 끝내면 1배로 돌아와 아래로 끌어 닫을 수 있고 더 크게 확대했으면 그대로 둔다")
    func pinchEndingJustAboveMinimumSnapsBack() {
        var zoom = squareInTallViewport()
        zoom.setScale(1.03)
        zoom.endPinch()
        #expect(zoom.scale == ImageViewerZoom.minimumScale)
        #expect(!zoom.isZoomed)
        zoom.pan(by: CGSize(width: 0, height: 30))
        let dismissed = zoom.endDrag(predictedTranslation: 90)
        #expect(dismissed)

        var zoomed = squareInTallViewport()
        zoomed.setScale(ImageViewerZoom.minimumScaleSnapLimit)
        zoomed.endPinch()
        #expect(zoomed.scale == ImageViewerZoom.minimumScaleSnapLimit)
        #expect(zoomed.isZoomed)
    }
}
