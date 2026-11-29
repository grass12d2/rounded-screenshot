import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import RoundedScreenshot

/// A unique directory under the system temporary folder, deleted when released.
/// Tests only ever read and write inside one of these.
final class TempDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RoundedScreenshotTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        // Restore permissions changed by a test so cleanup always succeeds.
        if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) {
            for case let child as URL in enumerator {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: child.path)
            }
        }
        try? FileManager.default.removeItem(at: url)
    }

    func file(_ name: String) -> URL { url.appendingPathComponent(name, isDirectory: false) }

    @discardableResult
    func folder(_ name: String) throws -> URL {
        let folder = url.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

/// 8-bit RGBA pixel, unpremultiplied.
struct RGBA: Equatable, CustomStringConvertible {
    var r, g, b, a: UInt8
    var description: String { "(\(r),\(g),\(b),\(a))" }
}

enum Fixtures {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// An image where every pixel is unique, so any rotation or flip is detectable.
    static func pattern(width: Int, height: Int, alpha: (Int, Int) -> UInt8 = { _, _ in 255 },
                        colorSpace: CGColorSpace = sRGB) -> CGImage {
        image(width: width, height: height, colorSpace: colorSpace) { x, y in
            RGBA(r: UInt8(10 + (x * 37) % 240), g: UInt8(10 + (y * 53) % 240), b: UInt8((x + y) % 2 == 0 ? 200 : 90),
                 a: alpha(x, y))
        }
    }

    static func solid(width: Int, height: Int, _ color: RGBA) -> CGImage {
        image(width: width, height: height) { _, _ in color }
    }

    /// Builds an image from unpremultiplied pixels addressed with a top-left origin.
    static func image(width: Int, height: Int, colorSpace: CGColorSpace = sRGB,
                      pixel: (Int, Int) -> RGBA) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let p = pixel(x, y)
                let i = (y * width + x) * 4
                bytes[i] = p.r; bytes[i + 1] = p.g; bytes[i + 2] = p.b; bytes[i + 3] = p.a
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    /// A 16-bit-per-channel RGBA image.
    static func deepImage(width: Int, height: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
                            space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                                | CGBitmapInfo.byteOrder16Little.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 0.3, green: 0.6, blue: 0.9, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    @discardableResult
    static func write(_ images: [CGImage], to url: URL, type: UTType,
                      properties: [CFString: Any] = [:]) throws -> URL {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil)
        else { throw FixtureError.cannotEncode(type) }
        for image in images { CGImageDestinationAddImage(dest, image, properties as CFDictionary) }
        guard CGImageDestinationFinalize(dest) else { throw FixtureError.cannotEncode(type) }
        return url
    }

    @discardableResult
    static func write(_ image: CGImage, to url: URL, type: UTType = .png,
                      properties: [CFString: Any] = [:]) throws -> URL {
        try write([image], to: url, type: type, properties: properties)
    }

    enum FixtureError: Error { case cannotEncode(UTType) }
}

/// Reads pixels back as unpremultiplied 8-bit sRGB, top-left origin.
struct PixelBuffer {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: width * 4, space: Fixtures.sRGB,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = data
    }

    init(contentsOf url: URL) throws {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        self.init(try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    /// Unpremultiplied value; colour channels are approximate when alpha is small.
    subscript(x: Int, y: Int) -> RGBA {
        let i = (y * width + x) * 4
        let a = bytes[i + 3]
        func un(_ v: UInt8) -> UInt8 {
            a == 0 ? 0 : UInt8(min(255, (Double(v) * 255 / Double(a)).rounded()))
        }
        return RGBA(r: un(bytes[i]), g: un(bytes[i + 1]), b: un(bytes[i + 2]), a: a)
    }
}

func imageProperties(_ url: URL) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
}

func directoryContents(_ url: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
}
