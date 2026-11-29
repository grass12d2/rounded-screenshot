import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import RoundedScreenshot

@Suite("Rounded corner rendering")
struct RenderingTests {
    @Test("Radius is clamped to half the shorter side", arguments: [
        (40.0, 200, 100, 40.0),
        (80.0, 200, 100, 50.0),
        (500.0, 31, 1000, 15.5),
        (0.0, 10, 10, 0.0),
        (-5.0, 10, 10, 0.0),
        (Double.nan, 10, 10, 0.0),
        (20.0, 0, 10, 0.0),
    ])
    func clamp(radius: Double, width: Int, height: Int, expected: Double) {
        #expect(RoundedCornerRenderer.clampedRadius(radius, width: width, height: height) == expected)
    }

    @Test func preservesDimensionsAndInteriorPixels() throws {
        let source = Fixtures.pattern(width: 120, height: 80)
        let output = try RoundedCornerRenderer.render(source, radius: 20)
        #expect(output.width == 120)
        #expect(output.height == 80)

        let before = PixelBuffer(source), after = PixelBuffer(output)
        // Everything outside the four corner squares is untouched.
        for y in 0..<80 {
            for x in 0..<120 {
                let inCorner = (x < 20 || x >= 100) && (y < 20 || y >= 60)
                if !inCorner { #expect(after[x, y] == before[x, y], "pixel \(x),\(y)") }
            }
        }
    }

    @Test func cornersBecomeTransparent() throws {
        let output = PixelBuffer(try RoundedCornerRenderer.render(Fixtures.pattern(width: 100, height: 100), radius: 30))
        for (x, y) in [(0, 0), (99, 0), (0, 99), (99, 99), (3, 3), (96, 96)] {
            #expect(output[x, y].a == 0, "corner pixel \(x),\(y) should be transparent")
        }
        // Points on the edges midway are fully opaque.
        for (x, y) in [(50, 0), (0, 50), (99, 50), (50, 99), (50, 50)] {
            #expect(output[x, y].a == 255, "edge pixel \(x),\(y) should be opaque")
        }
        // The curve is anti-aliased: some pixel along the diagonal is partially transparent.
        let diagonal = (0..<30).map { output[$0, $0].a }
        #expect(diagonal.contains { $0 > 0 && $0 < 255 })
    }

    @Test func zeroRadiusIsIdentity() throws {
        let source = Fixtures.pattern(width: 33, height: 17, alpha: { x, _ in UInt8(55 + x * 6) })
        let before = PixelBuffer(source), after = PixelBuffer(try RoundedCornerRenderer.render(source, radius: 0))
        for y in 0..<17 { for x in 0..<33 { #expect(after[x, y] == before[x, y]) } }
    }

    @Test func existingTransparencyIsKept() throws {
        // Fully transparent left half, half-transparent centre, opaque elsewhere.
        let source = Fixtures.image(width: 100, height: 100) { x, y in
            if x < 50 { return RGBA(r: 0, g: 0, b: 0, a: 0) }
            if (60..<70).contains(x), (40..<60).contains(y) { return RGBA(r: 200, g: 100, b: 50, a: 128) }
            return RGBA(r: 20, g: 120, b: 220, a: 255)
        }
        let output = PixelBuffer(try RoundedCornerRenderer.render(source, radius: 10))
        #expect(output[25, 50].a == 0)
        #expect(output[65, 50].a == 128)
        #expect(output[80, 50] == RGBA(r: 20, g: 120, b: 220, a: 255))
    }

    @Test func oversizedRadiusMakesAPill() throws {
        let output = PixelBuffer(try RoundedCornerRenderer.render(Fixtures.solid(width: 200, height: 50, .init(r: 1, g: 2, b: 3, a: 255)), radius: 5000))
        #expect(output[0, 25].a > 0) // left edge midpoint still touches
        #expect(output[0, 0].a == 0)
        #expect(output[100, 25].a == 255)
    }

    @Test func sixteenBitSourcesStaySixteenBit() throws {
        let output = try RoundedCornerRenderer.render(Fixtures.deepImage(width: 40, height: 40), radius: 8)
        #expect(output.bitsPerComponent == 16)
    }

    @Test func colorSpaceIsPreserved() throws {
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let output = try RoundedCornerRenderer.render(Fixtures.pattern(width: 20, height: 20, colorSpace: p3), radius: 4)
        #expect(output.colorSpace?.name == CGColorSpace.displayP3)
    }
}

/// EXIF orientations, checked against the mapping defined by the EXIF specification
/// (not against ImageIO), so a double rotation or a wrong mirror is caught.
@Suite("EXIF orientation")
struct OrientationTests {
    static let storedWidth = 7
    static let storedHeight = 4

    /// Which stored pixel should appear at display position (x, y), top-left origin.
    static func storedPixel(forDisplay x: Int, _ y: Int, orientation: Int) -> (Int, Int) {
        let w = storedWidth, h = storedHeight
        switch orientation {
        case 1: return (x, y)
        case 2: return (w - 1 - x, y)
        case 3: return (w - 1 - x, h - 1 - y)
        case 4: return (x, h - 1 - y)
        case 5: return (y, x)
        case 6: return (y, h - 1 - x)
        case 7: return (w - 1 - y, h - 1 - x)
        case 8: return (w - 1 - y, x)
        default: fatalError()
        }
    }

    @Test("Decoder + renderer apply orientation exactly once", arguments: 1...8)
    func orientation(_ value: Int) throws {
        let temp = try TempDirectory()
        let stored = Fixtures.pattern(width: Self.storedWidth, height: Self.storedHeight)
        let url = try Fixtures.write(stored, to: temp.file("o\(value).tiff"), type: .tiff,
                                     properties: [kCGImagePropertyOrientation: value])

        let swaps = value >= 5
        let info = try ImageDecoder.info(for: url)
        #expect(info.pixelWidth == (swaps ? Self.storedHeight : Self.storedWidth))
        #expect(info.pixelHeight == (swaps ? Self.storedWidth : Self.storedHeight))

        let decoded = try ImageDecoder.decode(url)
        #expect(decoded.orientation.rawValue == UInt32(value))
        let output = try RoundedCornerRenderer.render(decoded.image, orientation: decoded.orientation, radius: 0)
        #expect(output.width == info.pixelWidth)
        #expect(output.height == info.pixelHeight)

        let expected = PixelBuffer(stored), actual = PixelBuffer(output)
        for y in 0..<actual.height {
            for x in 0..<actual.width {
                let (sx, sy) = Self.storedPixel(forDisplay: x, y, orientation: value)
                #expect(actual[x, y] == expected[sx, sy], "orientation \(value) at \(x),\(y)")
            }
        }
    }

    @Test("Exported file is upright and carries no orientation tag")
    func exportedOrientation() throws {
        let temp = try TempDirectory()
        let url = try Fixtures.write(Fixtures.pattern(width: 60, height: 40), to: temp.file("rotated.jpg"), type: .jpeg,
                                     properties: [kCGImagePropertyOrientation: 6, kCGImageDestinationLossyCompressionQuality: 1.0])
        let output = try ImageExporter.export(url, radius: 10, outputFolder: nil)
        let props = try imageProperties(output)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 40)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 60)
        let orientation = (props[kCGImagePropertyOrientation] as? Int) ?? 1
        #expect(orientation == 1)
    }
}

@Suite("Export pipeline")
struct ExportTests {
    @Test("Every supported input format exports a PNG", arguments: [
        UTType.png, .jpeg, .heic, .tiff, .bmp, .gif,
    ])
    func formats(_ type: UTType) throws {
        let temp = try TempDirectory()
        let ext = type.preferredFilenameExtension ?? "img"
        let source = try Fixtures.write(Fixtures.pattern(width: 64, height: 48), to: temp.file("shot.\(ext)"), type: type)
        let output = try ImageExporter.export(source, radius: 12, outputFolder: nil)

        #expect(output.lastPathComponent == "shot-rounded.png")
        #expect(output.deletingLastPathComponent().standardizedFileURL == temp.url.standardizedFileURL)
        let props = try imageProperties(output)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 64)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 48)
        let source2 = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
        #expect(CGImageSourceGetType(source2) as String? == UTType.png.identifier)
        let pixels = try PixelBuffer(contentsOf: output)
        #expect(pixels[0, 0].a == 0)
        #expect(pixels[32, 24].a == 255)
    }

    @Test func heifInputIsAccepted() throws {
        let temp = try TempDirectory()
        // HEIF files with the .heif extension; encoded as HEIC (the common HEIF variant).
        let source = try Fixtures.write(Fixtures.pattern(width: 32, height: 32), to: temp.file("photo.heif"), type: .heic)
        let info = try ImageDecoder.info(for: source)
        #expect(SupportedImageTypes.isSupported(typeIdentifier: info.typeIdentifier))
        _ = try ImageExporter.export(source, radius: 4, outputFolder: nil)
        #expect(try directoryContents(temp.url) == ["photo-rounded.png", "photo.heif"])
    }

    @Test func animatedGIFUsesFirstFrame() throws {
        let temp = try TempDirectory()
        let red = Fixtures.solid(width: 30, height: 30, .init(r: 255, g: 0, b: 0, a: 255))
        let blue = Fixtures.solid(width: 30, height: 30, .init(r: 0, g: 0, b: 255, a: 255))
        let url = try Fixtures.write([red, blue], to: temp.file("anim.gif"), type: .gif)

        let info = try ImageDecoder.info(for: url)
        #expect(info.frameCount == 2)
        #expect(info.isAnimatedGIF)

        let output = try ImageExporter.export(url, radius: 5, outputFolder: nil)
        let centre = try PixelBuffer(contentsOf: output)[15, 15]
        #expect(centre.r > 240 && centre.b < 15, "expected the first (red) frame, got \(centre)")
    }

    @Test func outputFolderIsUsedWhenSet() throws {
        let temp = try TempDirectory()
        let input = try temp.folder("in"), out = try temp.folder("out")
        let source = try Fixtures.write(Fixtures.pattern(width: 20, height: 20), to: input.appendingPathComponent("a.png"))
        let output = try ImageExporter.export(source, radius: 4, outputFolder: out)
        #expect(output.deletingLastPathComponent().standardizedFileURL == out.standardizedFileURL)
        #expect(try directoryContents(input) == ["a.png"])
    }

    @Test func sourceFileIsNeverModified() throws {
        let temp = try TempDirectory()
        let source = try Fixtures.write(Fixtures.pattern(width: 50, height: 50), to: temp.file("keep.png"))
        let before = try Data(contentsOf: source)
        _ = try ImageExporter.export(source, radius: 10, outputFolder: nil)
        #expect(try Data(contentsOf: source) == before)
    }

    @Test func dpiIsPreserved() throws {
        let temp = try TempDirectory()
        let source = try Fixtures.write(Fixtures.pattern(width: 20, height: 20), to: temp.file("dpi.png"),
                                        properties: [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144])
        let output = try ImageExporter.export(source, radius: 4, outputFolder: nil)
        let props = try imageProperties(output)
        #expect((props[kCGImagePropertyDPIWidth] as? Double).map { abs($0 - 144) < 1 } == true)
    }

    @Test func displayP3ProfileIsPreserved() throws {
        let temp = try TempDirectory()
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let source = try Fixtures.write(Fixtures.pattern(width: 20, height: 20, colorSpace: p3), to: temp.file("p3.png"))
        let output = try ImageExporter.export(source, radius: 4, outputFolder: nil)
        let imageSource = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(imageSource, 0, nil))
        let name = image.colorSpace?.name as String?
        #expect(name == CGColorSpace.displayP3 as String, "got \(name ?? "nil")")
    }

    @Test func corruptFileFailsWithFriendlyError() throws {
        let temp = try TempDirectory()
        let url = temp.file("broken.png")
        try Data("this is not an image".utf8).write(to: url)
        #expect(throws: AppError.unreadableImage) { try ImageExporter.export(url, radius: 10, outputFolder: nil) }
        #expect(try directoryContents(temp.url) == ["broken.png"], "no partial output is left behind")
    }

    @Test func missingFileReportsFileMissing() throws {
        let temp = try TempDirectory()
        #expect(throws: AppError.fileMissing) {
            try ImageExporter.export(temp.file("gone.png"), radius: 10, outputFolder: nil)
        }
    }

    @Test func missingOutputFolderIsReported() throws {
        let temp = try TempDirectory()
        let source = try Fixtures.write(Fixtures.pattern(width: 10, height: 10), to: temp.file("a.png"))
        #expect(throws: AppError.outputFolderUnavailable) {
            try ImageExporter.export(source, radius: 2, outputFolder: temp.url.appendingPathComponent("nope"))
        }
    }

    @Test func readOnlyFolderReportsPermissionError() throws {
        let temp = try TempDirectory()
        let locked = try temp.folder("locked")
        let source = try Fixtures.write(Fixtures.pattern(width: 10, height: 10), to: temp.file("a.png"))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        #expect(throws: AppError.writePermissionDenied) {
            try ImageExporter.export(source, radius: 2, outputFolder: locked)
        }
    }

    @Test func errorsHaveFriendlyMessages() {
        let all: [AppError] = [.fileMissing, .readPermissionDenied, .unsupportedFormat, .unreadableImage,
                               .imageTooLarge, .insufficientMemory, .processingFailed, .outputFolderUnavailable,
                               .writePermissionDenied, .readOnlyVolume, .diskFull, .noAvailableFilename, .exportFailed]
        for error in all {
            let message = error.localizedDescription
            #expect(!message.isEmpty)
            #expect(!message.contains("NSCocoaErrorDomain"))
        }
        #expect(AppError.fromWriteErrno(ENOSPC) == .diskFull)
        #expect(AppError.fromWriteErrno(EROFS) == .readOnlyVolume)
        #expect(AppError.fromWriteErrno(EACCES) == .writePermissionDenied)
    }
}

@Suite("Preview")
struct PreviewTests {
    /// The preview renders a downscaled copy with the same renderer and a proportionally scaled radius,
    /// so the visible corner matches the export.
    @Test func previewMatchesExportShape() throws {
        let temp = try TempDirectory()
        let source = try Fixtures.write(Fixtures.solid(width: 2000, height: 1000, .init(r: 9, g: 99, b: 199, a: 255)),
                                        to: temp.file("big.png"))
        let info = try ImageDecoder.info(for: source)
        let thumb = try #require(ImageDecoder.orientedThumbnail(of: source, maxPixelSize: 500))
        #expect(thumb.width == 500 && thumb.height == 250)

        let full = RoundedCornerRenderer.clampedRadius(200, width: info.pixelWidth, height: info.pixelHeight)
        let preview = PixelBuffer(try RoundedCornerRenderer.render(thumb, radius: full * 500 / 2000))
        let export = try PixelBuffer(contentsOf: ImageExporter.export(source, radius: 200, outputFolder: nil))

        // Sample the corner region on a coarse grid: transparency must agree (allowing for edge pixels).
        var mismatches = 0
        for py in stride(from: 0, to: 60, by: 2) {
            for px in stride(from: 0, to: 60, by: 2) {
                let p = preview[px, py].a, e = export[px * 4 + 2, py * 4 + 2].a
                if (p > 128) != (e > 128) { mismatches += 1 }
            }
        }
        #expect(mismatches <= 2)
    }
}
