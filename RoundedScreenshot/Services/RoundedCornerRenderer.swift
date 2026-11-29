import CoreGraphics
import ImageIO
import Foundation

/// Applies a rounded-rectangle alpha mask to an image.
///
/// The same renderer is used for previews and for export, so what you see is what you get.
enum RoundedCornerRenderer {
    /// Upper bound for the bitmap allocated while rendering (bytes).
    static let maxBitmapBytes = 3 * 1024 * 1024 * 1024

    /// The largest radius that fits the image: half of its shorter side.
    static func clampedRadius(_ radius: Double, width: Int, height: Int) -> Double {
        guard radius.isFinite, radius > 0, width > 0, height > 0 else { return 0 }
        return min(radius, Double(min(width, height)) / 2)
    }

    /// Renders `image` upright (applying `orientation`) with its four corners cut to `radius` pixels.
    ///
    /// - Pixel dimensions are preserved (no crop, no scaling).
    /// - Pixels are copied 1:1 (no interpolation) in the image's own RGB color space.
    /// - The rounded mask is combined with any existing alpha.
    static func render(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        radius: Double
    ) throws -> CGImage {
        let rawWidth = image.width, rawHeight = image.height
        guard rawWidth > 0, rawHeight > 0 else { throw AppError.unreadableImage }
        let width = orientation.swapsDimensions ? rawHeight : rawWidth
        let height = orientation.swapsDimensions ? rawWidth : rawHeight

        let isDeep = image.bitsPerComponent > 8
        let bitsPerComponent = isDeep ? 16 : 8
        let bytesPerPixel = isDeep ? 8 : 4
        let (pixels, overflow1) = width.multipliedReportingOverflow(by: height)
        let (bytes, overflow2) = pixels.multipliedReportingOverflow(by: bytesPerPixel)
        guard !overflow1, !overflow2, bytes <= maxBitmapBytes else { throw AppError.imageTooLarge }

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: bitsPerComponent,
            bytesPerRow: 0,
            space: outputColorSpace(for: image),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw AppError.insufficientMemory }

        context.interpolationQuality = .none
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)

        let r = clampedRadius(radius, width: width, height: height)
        if r > 0 {
            let bounds = CGRect(x: 0, y: 0, width: width, height: height)
            context.addPath(CGPath(roundedRect: bounds, cornerWidth: r, cornerHeight: r, transform: nil))
            context.clip()
        }

        context.concatenate(orientation.displayTransform(width: rawWidth, height: rawHeight))
        context.draw(image, in: CGRect(x: 0, y: 0, width: rawWidth, height: rawHeight))

        guard let output = context.makeImage() else { throw AppError.processingFailed }
        return output
    }

    /// Keeps the source's RGB color space so colors are not converted; falls back to sRGB
    /// for grayscale, CMYK, or other spaces that can't back an RGBA bitmap.
    static func outputColorSpace(for image: CGImage) -> CGColorSpace {
        if let space = image.colorSpace {
            if space.model == .rgb, space.supportsOutput { return space }
            if space.model == .indexed, let base = space.baseColorSpace,
               base.model == .rgb, base.supportsOutput { return base }
        }
        return CGColorSpace(name: CGColorSpace.sRGB)!
    }
}
