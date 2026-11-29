import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Lightweight metadata read from an image header, without decoding pixels.
struct ImageInfo: Sendable, Equatable {
    /// Width as displayed, i.e. after applying the orientation metadata.
    let pixelWidth: Int
    /// Height as displayed, i.e. after applying the orientation metadata.
    let pixelHeight: Int
    let typeIdentifier: String
    let frameCount: Int

    var formatName: String { SupportedImageTypes.displayName(for: typeIdentifier) }
    var isAnimatedGIF: Bool { UTType(typeIdentifier) == .gif && frameCount > 1 }
}

/// A decoded, full-resolution image together with the metadata needed to export it.
struct DecodedImage {
    /// Pixel data exactly as stored in the file (orientation not yet applied).
    let image: CGImage
    let orientation: CGImagePropertyOrientation
    /// Resolution of the *displayed* image, if the file declares one.
    let dpi: (width: Double, height: Double)?
}

/// ImageIO-based decoding. All functions are synchronous and safe to call off the main thread.
enum ImageDecoder {
    static func info(for url: URL) throws -> ImageInfo {
        let source = try openSource(url)
        let properties = try properties(of: source)
        guard let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0
        else { throw AppError.unreadableImage }

        let swaps = orientation(from: properties).swapsDimensions
        return ImageInfo(
            pixelWidth: swaps ? height : width,
            pixelHeight: swaps ? width : height,
            typeIdentifier: (CGImageSourceGetType(source) as String?) ?? "",
            frameCount: CGImageSourceGetCount(source)
        )
    }

    /// Decodes the first frame at full resolution. For GIFs this is the first frame only.
    static func decode(_ url: URL) throws -> DecodedImage {
        let source = try openSource(url)
        let properties = try properties(of: source)
        let options = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            throw AppError.unreadableImage
        }
        let orientation = orientation(from: properties)
        var dpi: (Double, Double)?
        if let x = (properties[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue,
           let y = (properties[kCGImagePropertyDPIHeight] as? NSNumber)?.doubleValue,
           x > 0, y > 0 {
            dpi = orientation.swapsDimensions ? (y, x) : (x, y)
        }
        return DecodedImage(image: image, orientation: orientation, dpi: dpi)
    }

    /// A downscaled image with orientation already applied, for thumbnails and previews.
    static func orientedThumbnail(of url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = try? openSource(url) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: - Helpers

    private static func openSource(_ url: URL) throws -> CGImageSource {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { throw AppError.fileMissing }
        guard fileManager.isReadableFile(atPath: url.path) else { throw AppError.readPermissionDenied }

        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else {
            throw AppError.unreadableImage
        }
        guard let type = CGImageSourceGetType(source) as String? else {
            // Unrecognisable data: a damaged image if the name says it should be one.
            throw SupportedImageTypes.extensionLooksSupported(url) ? AppError.unreadableImage : AppError.unsupportedFormat
        }
        guard SupportedImageTypes.isSupported(typeIdentifier: type) else { throw AppError.unsupportedFormat }
        guard CGImageSourceGetCount(source) > 0 else { throw AppError.unreadableImage }
        return source
    }

    private static func properties(of source: CGImageSource) throws -> [CFString: Any] {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw AppError.unreadableImage
        }
        return properties
    }

    private static func orientation(from properties: [CFString: Any]) -> CGImagePropertyOrientation {
        guard let raw = (properties[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value,
              let orientation = CGImagePropertyOrientation(rawValue: raw)
        else { return .up }
        return orientation
    }
}

extension CGImagePropertyOrientation {
    /// Orientations 5–8 rotate the image by 90°, swapping width and height.
    var swapsDimensions: Bool {
        switch self {
        case .left, .leftMirrored, .right, .rightMirrored: true
        default: false
        }
    }

    /// The transform (in CoreGraphics' bottom-left coordinate space) that maps stored pixels,
    /// drawn into `CGRect(0, 0, width, height)`, onto a canvas of the displayed size.
    ///
    /// `width`/`height` are the dimensions of the stored (unrotated) pixel data.
    func displayTransform(width: Int, height: Int) -> CGAffineTransform {
        let w = CGFloat(width), h = CGFloat(height)
        return switch self {
        case .up: .identity
        case .upMirrored: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0)
        case .down: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case .downMirrored: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h)
        case .leftMirrored: CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: h, ty: w) // EXIF 5
        case .right: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w) // EXIF 6
        case .rightMirrored: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0) // EXIF 7
        case .left: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0) // EXIF 8
        }
    }
}
