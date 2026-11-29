import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class QueueItem: Identifiable {
    enum Status: Equatable {
        case queued
        case processing
        case completed(output: URL)
        case failed(AppError)
    }

    let id = UUID()
    let url: URL
    let identity: FileIdentity
    /// `nil` when the file couldn't be read when it was added (the item is then `.failed`).
    let info: ImageInfo?
    var status: Status
    private(set) var thumbnail: CGImage?
    @ObservationIgnored private var isLoadingThumbnail = false

    init(file: DiscoveredFile, info: ImageInfo?, status: Status) {
        self.url = file.url
        self.identity = file.identity
        self.info = info
        self.status = status
    }

    var fileName: String { url.lastPathComponent }

    /// Parent folder, abbreviated with `~` for the home folder.
    var folderDisplayPath: String {
        (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }

    var outputURL: URL? {
        if case .completed(let output) = status { output } else { nil }
    }

    var error: AppError? {
        if case .failed(let error) = status { error } else { nil }
    }

    func loadThumbnailIfNeeded(maxPixelSize: Int = 96) async {
        guard thumbnail == nil, info != nil, !isLoadingThumbnail else { return }
        isLoadingThumbnail = true
        defer { isLoadingThumbnail = false }
        let url = url
        let image = await Task.detached(priority: .utility) {
            ImageDecoder.orientedThumbnail(of: url, maxPixelSize: maxPixelSize)
        }.value
        thumbnail = image
    }
}
