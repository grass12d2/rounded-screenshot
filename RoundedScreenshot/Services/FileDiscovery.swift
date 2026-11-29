import Foundation

/// Identifies a file independently of the path used to reach it (symlinks, case differences).
struct FileIdentity: Hashable, Sendable {
    let device: UInt64
    let inode: UInt64

    init?(url: URL) {
        var info = stat()
        let ok = url.withUnsafeFileSystemRepresentation { path in
            path.map { stat($0, &info) == 0 } ?? false
        }
        guard ok else { return nil }
        device = UInt64(UInt32(bitPattern: info.st_dev))
        inode = UInt64(info.st_ino)
    }
}

struct DiscoveredFile: Sendable {
    let url: URL
    let identity: FileIdentity
}

struct DiscoveryResult: Sendable {
    var files: [DiscoveredFile] = []
    var unsupportedCount = 0
    var duplicateCount = 0
    var previousOutputCount = 0
    var inaccessible: [URL] = []
}

/// Expands dropped/selected items into a de-duplicated list of candidate image files.
enum FileDiscovery {
    /// Top-level system locations that are never descended into while scanning.
    static let excludedDirectories: Set<String> = [
        "/System", "/Library", "/private", "/usr", "/bin", "/sbin", "/dev", "/cores", "/opt",
        NSHomeDirectory() + "/Library",
    ]

    /// - Parameters:
    ///   - inputs: Files and/or folders chosen by the user.
    ///   - known: Identities already in the queue; matching files are reported as duplicates.
    static func discover(_ inputs: [URL], excluding known: Set<FileIdentity> = []) -> DiscoveryResult {
        var collector = Collector(seen: known)

        for input in inputs where input.isFileURL {
            let url = input.standardizedFileURL
            // A folder or file the user picked explicitly is honoured even if it is a symlink or hidden.
            let target = url.resolvingSymlinksInPath()
            guard let values = try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isRegularFileKey])
            else {
                collector.result.inaccessible.append(url)
                continue
            }
            if values.isDirectory == true, values.isPackage != true {
                scan(directory: target, into: &collector)
            } else if values.isRegularFile == true {
                collector.add(url)
            } else {
                collector.result.unsupportedCount += 1
            }
        }
        return collector.result
    }

    /// Accumulates results and tracks which files have already been seen.
    private struct Collector {
        var result = DiscoveryResult()
        var seen: Set<FileIdentity>

        mutating func add(_ url: URL) {
            guard let identity = FileIdentity(url: url) else {
                result.inaccessible.append(url)
                return
            }
            if seen.insert(identity).inserted {
                result.files.append(DiscoveredFile(url: url, identity: identity))
            } else {
                result.duplicateCount += 1
            }
        }
    }

    private final class ErrorCollector: @unchecked Sendable {
        var urls: [URL] = []
    }

    private static func scan(directory: URL, into collector: inout Collector) {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let errors = ErrorCollector()
        // The enumerator never descends into symlinked directories, so link loops cannot recurse.
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, _ in
                errors.urls.append(url)
                return true // keep scanning the rest
            }
        ) else {
            collector.result.inaccessible.append(directory)
            return
        }

        while let url = enumerator.nextObject() as? URL {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true {
                if excludedDirectories.contains(url.standardizedFileURL.path) { enumerator.skipDescendants() }
                continue
            }
            if values?.isSymbolicLink == true {
                // Accept links to image files, ignore links to folders.
                let resolved = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey])
                guard resolved?.isRegularFile == true else { continue }
            } else if values?.isRegularFile != true {
                continue
            }

            guard SupportedImageTypes.extensionLooksSupported(url) else {
                collector.result.unsupportedCount += 1
                continue
            }
            if isPreviousOutput(url) {
                collector.result.previousOutputCount += 1
                continue
            }
            collector.add(url)
        }
        collector.result.inaccessible.append(contentsOf: errors.urls)
    }

    /// `name-rounded.png` or `name-rounded-7.png` — files this app produced earlier.
    /// Skipped during folder scans so re-scanning a folder doesn't round images twice.
    static func isPreviousOutput(_ url: URL) -> Bool {
        guard url.pathExtension.lowercased() == "png" else { return false }
        let name = url.deletingPathExtension().lastPathComponent
        if name.hasSuffix(OutputWriter.suffix) { return true }
        guard let dash = name.lastIndex(of: "-") else { return false }
        let number = name[name.index(after: dash)...]
        guard !number.isEmpty, number.allSatisfy(\.isASCII), number.allSatisfy(\.isNumber) else { return false }
        return name[..<dash].hasSuffix(OutputWriter.suffix)
    }
}
