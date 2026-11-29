import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Output destination, naming, and collision-safe file creation.
enum OutputWriter {
    static let suffix = "-rounded"
    static let maxAttempts = 10_000

    /// The output folder if one is selected; otherwise the folder containing the source image.
    static func directory(for source: URL, outputFolder: URL?) -> URL {
        outputFolder ?? source.deletingLastPathComponent()
    }

    /// `Screenshot.png` → `Screenshot-rounded`
    static func baseName(for source: URL) -> String {
        var name = source.deletingPathExtension().lastPathComponent
        // Keep the final name within the 255-byte file name limit, leaving room for "-rounded-9999.png".
        while name.utf8.count > 230 { name.removeLast() }
        return name + suffix
    }

    /// Attempt 1 → `base.png`, attempt 2 → `base-2.png`, …
    static func fileName(base: String, attempt: Int) -> String {
        attempt <= 1 ? "\(base).png" : "\(base)-\(attempt).png"
    }

    static func validateDirectory(_ directory: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else { throw AppError.outputFolderUnavailable }
    }

    /// Writes `data` to the first free name `base.png`, `base-2.png`, `base-3.png`, … in `directory`.
    ///
    /// Each candidate is created with `O_CREAT | O_EXCL`, which atomically fails if *any* file
    /// with that name exists — so an existing file can never be overwritten, even if it appears
    /// between our checks (other apps, or earlier files in the same batch).
    static func writeNewFile(_ data: Data, baseName base: String, in directory: URL) throws -> URL {
        for attempt in 1...maxAttempts {
            let url = directory.appendingPathComponent(fileName(base: base, attempt: attempt), isDirectory: false)
            let fd = url.withUnsafeFileSystemRepresentation { path -> Int32 in
                guard let path else { return -1 }
                return open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o644)
            }
            if fd < 0 {
                let code = errno
                if code == EEXIST { continue }
                throw AppError.fromWriteErrno(code)
            }

            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            do {
                try handle.write(contentsOf: data)
                try handle.close()
            } catch {
                // Remove only the file we just created ourselves.
                try? handle.close()
                url.withUnsafeFileSystemRepresentation { path in _ = path.map { unlink($0) } }
                let mapped = AppError.wrap(error)
                throw mapped == .processingFailed ? AppError.exportFailed : mapped
            }
            return url
        }
        throw AppError.noAvailableFilename
    }
}

enum PNGEncoder {
    static func encode(_ image: CGImage, dpi: (width: Double, height: Double)?) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData, UTType.png.identifier as CFString, 1, nil
        ) else { throw AppError.exportFailed }

        var properties: [CFString: Any] = [:]
        if let dpi {
            properties[kCGImagePropertyDPIWidth] = dpi.width
            properties[kCGImagePropertyDPIHeight] = dpi.height
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw AppError.exportFailed }
        return data as Data
    }
}

/// Decode → round → encode → write, for one file. Runs off the main thread.
enum ImageExporter {
    static func export(_ source: URL, radius: Double, outputFolder: URL?) throws -> URL {
        let directory = OutputWriter.directory(for: source, outputFolder: outputFolder)
        try OutputWriter.validateDirectory(directory)

        return try autoreleasepool {
            let data: Data = try autoreleasepool {
                let decoded = try ImageDecoder.decode(source)
                let rounded = try RoundedCornerRenderer.render(
                    decoded.image, orientation: decoded.orientation, radius: radius
                )
                return try PNGEncoder.encode(rounded, dpi: decoded.dpi)
            }
            return try OutputWriter.writeNewFile(data, baseName: OutputWriter.baseName(for: source), in: directory)
        }
    }
}
