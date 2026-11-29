import Foundation
import UniformTypeIdentifiers

/// The image formats Rounded Screenshot accepts as input.
///
/// Format detection is done by ImageIO (`CGImageSourceGetType`); file extensions are only
/// used as a cheap pre-filter while scanning folders.
enum SupportedImageTypes {
    static let types: [UTType] = [.png, .jpeg, .heic, .heif, .tiff, .bmp, .gif, .webP]

    static let displayList = "PNG, JPEG, HEIC, HEIF, TIFF, BMP, GIF, WebP"

    /// Whether an ImageIO type identifier is one we can process.
    static func isSupported(typeIdentifier: String) -> Bool {
        guard let type = UTType(typeIdentifier) else { return false }
        return types.contains { type.conforms(to: $0) }
    }

    /// Whether the file name extension suggests a supported image.
    static func extensionLooksSupported(_ url: URL) -> Bool {
        let ext = url.pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return types.contains { type.conforms(to: $0) }
    }

    static func displayName(for typeIdentifier: String) -> String {
        guard let type = UTType(typeIdentifier) else { return String(localized: "Image") }
        switch type {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .heic: return "HEIC"
        case .heif: return "HEIF"
        case .tiff: return "TIFF"
        case .bmp: return "BMP"
        case .gif: return "GIF"
        case .webP: return "WebP"
        default: return type.preferredFilenameExtension?.uppercased() ?? String(localized: "Image")
        }
    }
}
