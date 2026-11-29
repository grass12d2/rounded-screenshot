import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// Where small user preferences are kept. `UserDefaults` in the app; an in-memory store in tests.
protocol SettingsStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: SettingsStore {}

/// Summary of the current or most recent processing run.
struct BatchSummary: Equatable {
    var completed = 0
    var failed = 0
    var outputs: [URL] = []
    var isFinished = false
    var wasStopped = false

    /// Distinct folders that received output files, in first-use order.
    var outputFolders: [URL] {
        var seen = Set<URL>()
        return outputs.map { $0.deletingLastPathComponent() }.filter { seen.insert($0).inserted }
    }
}

@MainActor
@Observable
final class AppModel {
    static let defaultRadius = 40
    static let sliderRange = 0...100
    static let fieldRange = 0...5_000
    static let radiusKey = "cornerRadius"

    // MARK: State

    private(set) var items: [QueueItem] = []
    var selection: Set<QueueItem.ID> = []

    /// Corner radius in image pixels. Persisted between launches.
    private(set) var radius: Int

    /// Global output folder. `nil` means "next to each original". Not persisted.
    private(set) var outputFolder: URL?

    private(set) var isProcessing = false
    private(set) var currentItem: QueueItem?
    private(set) var batch: BatchSummary?

    private(set) var activeScans = 0
    var isScanning: Bool { activeScans > 0 }

    /// One-line message about skipped files after adding items.
    var notice: String?

    @ObservationIgnored private var knownIdentities = Set<FileIdentity>()
    @ObservationIgnored private var processingTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: SettingsStore

    init(defaults: SettingsStore = UserDefaults.standard) {
        self.defaults = defaults
        let stored = defaults.object(forKey: Self.radiusKey) as? Int
        radius = Self.clampRadius(stored ?? Self.defaultRadius)
    }

    // MARK: Derived

    var queuedCount: Int { items.count { $0.status == .queued } }
    var failedCount: Int { items.count { $0.error != nil } }
    var canProcess: Bool { !isProcessing && queuedCount > 0 }
    var canClear: Bool { !items.isEmpty && !isProcessing }

    /// Progress of the running batch, including items added while it runs.
    var batchProgress: (done: Int, total: Int) {
        let done = (batch?.completed ?? 0) + (batch?.failed ?? 0)
        return (done, done + queuedCount + (currentItem == nil ? 0 : 1))
    }

    /// The item shown in the preview: the first selected item in queue order.
    var previewItem: QueueItem? {
        items.first { selection.contains($0.id) }
    }

    // MARK: Radius

    static func clampRadius(_ value: Int) -> Int {
        min(max(value, fieldRange.lowerBound), fieldRange.upperBound)
    }

    func setRadius(_ value: Int) {
        let clamped = Self.clampRadius(value)
        guard clamped != radius else { return }
        radius = clamped
        defaults.set(clamped, forKey: Self.radiusKey)
    }

    // MARK: Output folder

    func setOutputFolder(_ url: URL?) {
        guard !isProcessing else { return }
        outputFolder = url?.standardizedFileURL
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Output Folder")
        panel.prompt = String(localized: "Choose")
        panel.message = String(localized: "Rounded images will be saved in this folder.")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let outputFolder { panel.directoryURL = outputFolder }
        if panel.runModal() == .OK, let url = panel.url { setOutputFolder(url) }
    }

    // MARK: Adding items

    func presentAddImages() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Add Images")
        panel.prompt = String(localized: "Add")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = SupportedImageTypes.types
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func presentAddFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Add Folder")
        panel.prompt = String(localized: "Add")
        panel.message = String(localized: "Supported images in the selected folders and their subfolders will be added.")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { add(panel.urls) }
    }

    /// Adds files and folders. Scanning and header reading happen off the main thread;
    /// items appear in batches as they are found.
    @discardableResult
    func add(_ urls: [URL]) -> Task<Void, Never> {
        notice = nil
        activeScans += 1
        let known = knownIdentities
        return Task {
            defer { activeScans -= 1 }
            let discovery = await Task.detached(priority: .userInitiated) {
                FileDiscovery.discover(urls, excluding: known)
            }.value

            var unsupported = discovery.unsupportedCount
            var duplicates = discovery.duplicateCount
            var added: [QueueItem] = []

            for start in stride(from: 0, to: discovery.files.count, by: 64) {
                let chunk = Array(discovery.files[start..<min(start + 64, discovery.files.count)])
                let infos = await Task.detached(priority: .userInitiated) {
                    chunk.map { file -> (DiscoveredFile, Result<ImageInfo, AppError>) in
                        do { return (file, .success(try ImageDecoder.info(for: file.url))) }
                        catch { return (file, .failure(AppError.wrap(error))) }
                    }
                }.value

                for (file, result) in infos {
                    // Another add running concurrently may have queued the same file.
                    guard !knownIdentities.contains(file.identity) else {
                        duplicates += 1
                        continue
                    }
                    let item: QueueItem
                    switch result {
                    case .success(let info):
                        item = QueueItem(file: file, info: info, status: .queued)
                    case .failure(.unsupportedFormat) where !SupportedImageTypes.extensionLooksSupported(file.url):
                        unsupported += 1 // Not an image at all: skip quietly, mention in the notice.
                        continue
                    case .failure(let error):
                        item = QueueItem(file: file, info: nil, status: .failed(error))
                    }
                    knownIdentities.insert(file.identity)
                    items.append(item)
                    added.append(item)
                }
            }

            if selection.isEmpty, let first = added.first { selection = [first.id] }
            notice = Self.notice(
                added: added.count, unsupported: unsupported, duplicates: duplicates,
                previousOutputs: discovery.previousOutputCount, inaccessible: discovery.inaccessible.count
            )
        }
    }

    static func notice(added: Int, unsupported: Int, duplicates: Int, previousOutputs: Int, inaccessible: Int) -> String? {
        // Plural forms live in Localizable.xcstrings.
        var parts: [String] = []
        if unsupported > 0 { parts.append(String(localized: "\(unsupported) unsupported files")) }
        if duplicates > 0 { parts.append(String(localized: "\(duplicates) files already in the queue")) }
        if previousOutputs > 0 { parts.append(String(localized: "\(previousOutputs) already rounded images")) }
        if inaccessible > 0 { parts.append(String(localized: "\(inaccessible) unreadable items")) }
        guard !parts.isEmpty else { return added == 0 ? String(localized: "No supported images were found.") : nil }
        let list = ListFormatter.localizedString(byJoining: parts)
        return added == 0 ? String(localized: "No images added. Skipped \(list).") : String(localized: "Skipped \(list).")
    }

    // MARK: Removing items

    func remove(_ ids: Set<QueueItem.ID>) {
        let removable = items.filter { ids.contains($0.id) && $0.status != .processing }
        guard !removable.isEmpty else { return }
        let removedIDs = Set(removable.map(\.id))
        for item in removable { knownIdentities.remove(item.identity) }
        items.removeAll { removedIDs.contains($0.id) }
        selection.subtract(removedIDs)
    }

    func removeSelected() { remove(selection) }

    func clearQueue() {
        guard !isProcessing else { return }
        items.removeAll()
        knownIdentities.removeAll()
        selection.removeAll()
        batch = nil
        notice = nil
    }

    func clearCompleted() {
        remove(Set(items.filter { $0.outputURL != nil }.map(\.id)))
    }

    // MARK: Processing

    /// Re-queues failed items (only those that were readable when added could succeed).
    func retryFailed() {
        for item in items where item.error != nil { item.status = .queued }
    }

    func requeue(_ item: QueueItem) {
        guard item.status != .processing else { return }
        item.status = .queued
    }

    /// Processes all queued items one at a time. Items added while running are picked up too.
    @discardableResult
    func process() -> Task<Void, Never>? {
        guard canProcess else { return nil }
        isProcessing = true
        batch = BatchSummary()
        notice = nil
        // Settings are captured once so every image in the batch uses exactly the same values.
        let radius = Double(radius)
        let outputFolder = outputFolder

        let task = Task {
            while !Task.isCancelled, let item = items.first(where: { $0.status == .queued }) {
                item.status = .processing
                currentItem = item
                let source = item.url
                let result = await Task.detached(priority: .userInitiated) { () -> Result<URL, AppError> in
                    do { return .success(try ImageExporter.export(source, radius: radius, outputFolder: outputFolder)) }
                    catch { return .failure(AppError.wrap(error)) }
                }.value

                switch result {
                case .success(let output):
                    item.status = .completed(output: output)
                    batch?.completed += 1
                    batch?.outputs.append(output)
                case .failure(let error):
                    item.status = .failed(error)
                    batch?.failed += 1
                }
            }
            batch?.wasStopped = Task.isCancelled
            batch?.isFinished = true
            currentItem = nil
            isProcessing = false
            processingTask = nil
        }
        processingTask = task
        return task
    }

    /// Stops after the image currently being processed.
    func stop() {
        processingTask?.cancel()
    }

    func dismissBatchSummary() {
        guard batch?.isFinished == true else { return }
        batch = nil
    }

    // MARK: Finder

    func revealOutputs(in folder: URL? = nil) {
        guard let batch else { return }
        let files = batch.outputs.filter { folder == nil || $0.deletingLastPathComponent() == folder }
        if files.count > 500 {
            for folder in Set(files.map { $0.deletingLastPathComponent() }) { NSWorkspace.shared.open(folder) }
        } else {
            NSWorkspace.shared.activateFileViewerSelecting(files)
        }
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
