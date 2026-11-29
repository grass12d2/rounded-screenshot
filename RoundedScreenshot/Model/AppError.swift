import Foundation

/// Errors shown to the user. Messages are deliberately short and non-technical.
enum AppError: LocalizedError, Equatable, Sendable {
    case fileMissing
    case readPermissionDenied
    case unsupportedFormat
    case unreadableImage
    case imageTooLarge
    case insufficientMemory
    case processingFailed
    case outputFolderUnavailable
    case writePermissionDenied
    case readOnlyVolume
    case diskFull
    case noAvailableFilename
    case exportFailed

    var errorDescription: String? {
        switch self {
        case .fileMissing:
            String(localized: "The file no longer exists. It may have been moved or deleted.")
        case .readPermissionDenied:
            String(localized: "Rounded Screenshot doesn’t have permission to read this file.")
        case .unsupportedFormat:
            String(localized: "This file type isn’t supported. Use \(SupportedImageTypes.displayList).")
        case .unreadableImage:
            String(localized: "The image couldn’t be read. The file may be damaged.")
        case .imageTooLarge:
            String(localized: "This image is too large to process.")
        case .insufficientMemory:
            String(localized: "There isn’t enough memory to process this image.")
        case .processingFailed:
            String(localized: "The image couldn’t be processed.")
        case .outputFolderUnavailable:
            String(localized: "The output folder is unavailable. It may have been moved, deleted, or disconnected.")
        case .writePermissionDenied:
            String(localized: "Rounded Screenshot doesn’t have permission to save files in the output folder.")
        case .readOnlyVolume:
            String(localized: "The output folder is on a read-only disk.")
        case .diskFull:
            String(localized: "There isn’t enough disk space to save the image.")
        case .noAvailableFilename:
            String(localized: "No free file name could be found in the output folder.")
        case .exportFailed:
            String(localized: "The PNG file couldn’t be saved.")
        }
    }

    /// Maps a POSIX error from creating or writing an output file.
    static func fromWriteErrno(_ code: Int32) -> AppError {
        switch code {
        case EACCES, EPERM: .writePermissionDenied
        case ENOENT, ENOTDIR: .outputFolderUnavailable
        case EROFS: .readOnlyVolume
        case ENOSPC, EDQUOT: .diskFull
        default: .exportFailed
        }
    }

    /// Converts any error thrown while processing into a user-facing error.
    static func wrap(_ error: any Error) -> AppError {
        if let appError = error as? AppError { return appError }
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain { return fromWriteErrno(Int32(nsError.code)) }
        return .processingFailed
    }
}
