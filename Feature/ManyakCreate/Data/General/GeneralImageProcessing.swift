import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 사진 선택기에서 받아 방향을 반영해 줄여 둔 이미지입니다. 자르기 시트가 그리고 자를 때 씁니다.
public struct GeneralImageSource: Sendable {
    let id = UUID()
    let image: CGImage
    let kind: GeneralImageKind

    var pixelSize: CGSize { CGSize(width: image.width, height: image.height) }
}

/// 일반 제작 이미지의 형식 확인, 축소 디코딩과 자르기입니다. 화면 밖 실행기에서 돌립니다.
enum GeneralImageProcessing {
    static let maxBytes = 5 * 1024 * 1024
    /// 디코딩할 때 긴 변의 상한입니다. 출력 최대(1440)보다 커서 자른 결과가 흐려지지 않습니다.
    static let maxDecodeSide = 2048
    static let jpegQuality = 0.9

    /// 받은 바이트의 실제 형식입니다. 확장자나 선택기가 알린 형식은 보지 않습니다.
    static func format(of data: Data) -> UTType? {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if bytes.count == 12, bytes[0..<4].elementsEqual(Array("RIFF".utf8)),
            bytes[8..<12].elementsEqual(Array("WEBP".utf8))
        {
            return .webP
        }
        return nil
    }

    /// 형식(JPG, PNG, WEBP)과 5MB를 확인하고 방향 정보를 반영해 줄여 디코딩합니다. 조건에 맞지 않으면 `nil`입니다.
    static func prepare(_ data: Data, kind: GeneralImageKind) -> GeneralImageSource? {
        guard !data.isEmpty, data.count <= maxBytes, format(of: data) != nil else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDecodeSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            image.width > 0, image.height > 0
        else { return nil }
        return GeneralImageSource(image: image, kind: kind)
    }

    /// `rect`(픽셀) 영역을 잘라 비율에 맞는 크기로 줄인 JPEG입니다. 5MB를 넘으면 `nil`입니다.
    static func crop(_ source: GeneralImageSource, rect: CGRect) -> Data? {
        let bounds = CGRect(origin: .zero, size: source.pixelSize)
        let area = rect.integral.intersection(bounds)
        guard !area.isEmpty, let cropped = source.image.cropping(to: area) else { return nil }
        let output = GeneralCropGeometry.outputSize(for: area.size, ratio: source.kind.ratio)
        guard
            let context = CGContext(
                data: nil,
                width: Int(output.width),
                height: Int(output.height),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(origin: .zero, size: output))
        guard let scaled = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(
            destination,
            scaled,
            [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination), data.length <= maxBytes else { return nil }
        return data as Data
    }
}

/// 고정 비율 자르기 창의 계산입니다. 창은 이미지 밖으로 나가지 않습니다.
enum GeneralCropGeometry {
    static let maxZoom = 3.0
    /// 출력 한 단위의 최대 픽셀입니다. 표지는 1080x1440, 인물은 1440x1080까지입니다.
    static let maxOutputUnit = 360.0

    /// 확대 1배일 때 자를 영역의 크기입니다. 이미지 안에 들어가는 가장 큰 비율 창입니다.
    static func baseSize(image: CGSize, ratio: Double) -> CGSize {
        let width = min(image.width, image.height * ratio)
        return CGSize(width: width, height: width / ratio)
    }

    /// 확대 배율의 자를 영역 크기입니다.
    static func cropSize(image: CGSize, ratio: Double, zoom: Double) -> CGSize {
        let base = baseSize(image: image, ratio: ratio)
        let scale = min(max(zoom, 1), maxZoom)
        return CGSize(width: base.width / scale, height: base.height / scale)
    }

    /// 자를 영역의 가운데를 영역이 이미지 안에 있도록 맞춥니다.
    static func clampedCenter(_ center: CGPoint, image: CGSize, crop: CGSize) -> CGPoint {
        CGPoint(
            x: min(max(center.x, crop.width / 2), image.width - crop.width / 2),
            y: min(max(center.y, crop.height / 2), image.height - crop.height / 2)
        )
    }

    static func cropRect(image: CGSize, ratio: Double, zoom: Double, center: CGPoint) -> CGRect {
        let size = cropSize(image: image, ratio: ratio, zoom: zoom)
        let center = clampedCenter(center, image: image, crop: size)
        return CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    /// 출력 픽셀 크기입니다. 비율 단위(3:4 또는 4:3)를 지키고 영역보다 크게 늘리지 않습니다.
    static func outputSize(for area: CGSize, ratio: Double) -> CGSize {
        let portrait = ratio < 1
        let widthUnits = portrait ? 3.0 : 4.0
        let heightUnits = portrait ? 4.0 : 3.0
        let unit = min(max(min(area.width / widthUnits, area.height / heightUnits).rounded(.down), 1), maxOutputUnit)
        return CGSize(width: unit * widthUnits, height: unit * heightUnits)
    }
}

/// 자른 JPEG 임시 파일입니다. 앱 임시 디렉터리의 `general-story-images` 아래 고유 이름으로 씁니다.
///
/// 업로드 실패와 교체로 쓰지 않게 된 파일은 바로 지우고, 나머지는 폼 화면이 사라지며 이 객체가 해제될 때 지웁니다.
/// 종료로 남은 파일은 앱 시작 때 `clearDirectory()`가 지웁니다.
@MainActor
public final class GeneralImageFiles {
    nonisolated static var directory: URL {
        FileManager.default.temporaryDirectory.appending(path: "general-story-images", directoryHint: .isDirectory)
    }

    private var current: [GeneralImageSlot: URL] = [:]
    private var pending: Set<URL> = []

    /// 지난 실행이 남긴 파일을 지웁니다. 앱 시작 때 한 번 부릅니다.
    public nonisolated static func clearDirectory() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// 업로드 전 파일을 씁니다.
    func write(_ data: Data) -> URL? {
        let url = Self.directory.appending(path: "\(UUID().uuidString.lowercased()).jpg")
        do {
            try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            return nil
        }
        pending.insert(url)
        return url
    }

    /// 업로드한 파일을 그 자리의 파일로 두고 이전 파일을 지웁니다.
    func adopt(_ url: URL, for slot: GeneralImageSlot) {
        pending.remove(url)
        if let previous = current.updateValue(url, forKey: slot), previous != url { Self.remove(previous) }
    }

    /// 쓰지 않게 된 업로드 전 파일을 지웁니다.
    func discard(_ url: URL) {
        pending.remove(url)
        Self.remove(url)
    }

    /// 자리의 이미지를 지웠거나 자리가 없어졌으면 그 파일을 지웁니다.
    func release(_ slot: GeneralImageSlot) {
        if let url = current.removeValue(forKey: slot) { Self.remove(url) }
    }

    isolated deinit {
        for url in Array(current.values) + pending { Self.remove(url) }
    }

    private nonisolated static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
