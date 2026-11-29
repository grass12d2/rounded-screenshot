import Foundation
import Testing
@testable import RoundedScreenshot

@Suite("Output naming and collisions")
struct OutputNamingTests {
    @Test(arguments: [
        ("Screenshot.png", "Screenshot-rounded"),
        ("photo.final.jpg", "photo.final-rounded"),
        ("Ảnh chụp màn hình.HEIC", "Ảnh chụp màn hình-rounded"),
        ("noext", "noext-rounded"),
    ])
    func baseName(_ input: String, _ expected: String) {
        #expect(OutputWriter.baseName(for: URL(fileURLWithPath: "/tmp/\(input)")) == expected)
    }

    @Test func longNamesStayWithinFilesystemLimit() {
        let long = String(repeating: "é", count: 300) + ".png"
        let base = OutputWriter.baseName(for: URL(fileURLWithPath: "/tmp/\(long)"))
        #expect(base.hasSuffix("-rounded"))
        let full = OutputWriter.fileName(base: base, attempt: 9_999)
        #expect(full.utf8.count <= 255)
    }

    @Test func fileNames() {
        #expect(OutputWriter.fileName(base: "a-rounded", attempt: 1) == "a-rounded.png")
        #expect(OutputWriter.fileName(base: "a-rounded", attempt: 2) == "a-rounded-2.png")
        #expect(OutputWriter.fileName(base: "a-rounded", attempt: 12) == "a-rounded-12.png")
    }

    @Test func directoryDefaultsToSourceFolder() {
        let source = URL(fileURLWithPath: "/Users/someone/Pictures/x.png")
        #expect(OutputWriter.directory(for: source, outputFolder: nil).path == "/Users/someone/Pictures")
        let out = URL(fileURLWithPath: "/Users/someone/Out", isDirectory: true)
        #expect(OutputWriter.directory(for: source, outputFolder: out) == out)
    }

    @Test func neverOverwritesExistingFiles() throws {
        let temp = try TempDirectory()
        let existing = temp.file("shot-rounded.png")
        let sentinel = Data("do not touch".utf8)
        try sentinel.write(to: existing)

        let second = try OutputWriter.writeNewFile(Data([1]), baseName: "shot-rounded", in: temp.url)
        let third = try OutputWriter.writeNewFile(Data([2]), baseName: "shot-rounded", in: temp.url)

        #expect(second.lastPathComponent == "shot-rounded-2.png")
        #expect(third.lastPathComponent == "shot-rounded-3.png")
        #expect(try Data(contentsOf: existing) == sentinel)
        #expect(try Data(contentsOf: second) == Data([1]))
        #expect(try Data(contentsOf: third) == Data([2]))
    }

    @Test func fillsFirstFreeNumber() throws {
        let temp = try TempDirectory()
        for name in ["a-rounded.png", "a-rounded-2.png", "a-rounded-4.png"] {
            try Data("x".utf8).write(to: temp.file(name))
        }
        let url = try OutputWriter.writeNewFile(Data([9]), baseName: "a-rounded", in: temp.url)
        #expect(url.lastPathComponent == "a-rounded-3.png")
    }

    @Test func existingDirectoryWithOutputNameIsNotReplaced() throws {
        let temp = try TempDirectory()
        try temp.folder("a-rounded.png")
        let url = try OutputWriter.writeNewFile(Data([9]), baseName: "a-rounded", in: temp.url)
        #expect(url.lastPathComponent == "a-rounded-2.png")
    }

    @Test func danglingSymlinkIsNotFollowed() throws {
        let temp = try TempDirectory()
        let target = temp.file("elsewhere.txt")
        try FileManager.default.createSymbolicLink(at: temp.file("a-rounded.png"), withDestinationURL: target)
        let url = try OutputWriter.writeNewFile(Data([9]), baseName: "a-rounded", in: temp.url)
        #expect(url.lastPathComponent == "a-rounded-2.png")
        #expect(!FileManager.default.fileExists(atPath: target.path), "writing must not create the link's target")
    }

    @Test func exportingTwiceKeepsBothResults() throws {
        let temp = try TempDirectory()
        let source = try Fixtures.write(Fixtures.pattern(width: 20, height: 20), to: temp.file("img.png"))
        let first = try ImageExporter.export(source, radius: 4, outputFolder: nil)
        let firstData = try Data(contentsOf: first)
        let second = try ImageExporter.export(source, radius: 8, outputFolder: nil)
        #expect(first.lastPathComponent == "img-rounded.png")
        #expect(second.lastPathComponent == "img-rounded-2.png")
        #expect(try Data(contentsOf: first) == firstData)
    }

    @Test func concurrentWritersGetDistinctFiles() async throws {
        let temp = try TempDirectory()
        let directory = temp.url
        let urls = try await withThrowingTaskGroup(of: URL.self) { group in
            for i in 0..<16 {
                group.addTask { try OutputWriter.writeNewFile(Data([UInt8(i)]), baseName: "c-rounded", in: directory) }
            }
            return try await group.reduce(into: [URL]()) { $0.append($1) }
        }
        #expect(Set(urls.map(\.lastPathComponent)).count == 16)
        #expect(try directoryContents(directory).count == 16)
    }
}
