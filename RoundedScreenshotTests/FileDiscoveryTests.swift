import Foundation
import Testing
@testable import RoundedScreenshot

@Suite("File discovery")
struct FileDiscoveryTests {
    private func names(_ result: DiscoveryResult) -> [String] {
        result.files.map(\.url.lastPathComponent).sorted()
    }

    private func image(_ url: URL) throws {
        try Fixtures.write(Fixtures.pattern(width: 4, height: 4), to: url)
    }

    @Test func scansNestedFoldersAndFiltersByType() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let nested = try temp.folder("root/a/b/c")
        try image(root.appendingPathComponent("one.png"))
        try image(nested.appendingPathComponent("two.PNG"))
        try image(nested.appendingPathComponent("three.jpeg"))
        try Data("notes".utf8).write(to: root.appendingPathComponent("notes.txt"))

        let result = FileDiscovery.discover([root])
        #expect(names(result) == ["one.png", "three.jpeg", "two.PNG"])
        #expect(result.unsupportedCount == 1)
        #expect(result.inaccessible.isEmpty)
    }

    @Test func skipsHiddenFilesAndFolders() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        try image(root.appendingPathComponent(".hidden.png"))
        let hiddenDir = try temp.folder("root/.cache")
        try image(hiddenDir.appendingPathComponent("inside.png"))
        try image(root.appendingPathComponent("visible.png"))

        #expect(names(FileDiscovery.discover([root])) == ["visible.png"])
    }

    @Test func doesNotEnterPackages() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let bundle = try temp.folder("root/Fake.app/Contents/Resources")
        try image(bundle.appendingPathComponent("icon.png"))
        try image(root.appendingPathComponent("real.png"))

        #expect(names(FileDiscovery.discover([root])) == ["real.png"])
    }

    @Test func skipsPreviousOutputs() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        for name in ["shot.png", "shot-rounded.png", "shot-rounded-2.png", "my-rounded-photo.png"] {
            try image(root.appendingPathComponent(name))
        }
        let result = FileDiscovery.discover([root])
        #expect(names(result) == ["my-rounded-photo.png", "shot.png"])
        #expect(result.previousOutputCount == 2)
    }

    @Test func explicitlyChosenPreviousOutputIsAccepted() throws {
        let temp = try TempDirectory()
        let url = temp.file("x-rounded.png")
        try image(url)
        #expect(names(FileDiscovery.discover([url])) == ["x-rounded.png"])
    }

    @Test(arguments: [
        ("a-rounded.png", true), ("a-rounded-2.png", true), ("a-rounded-15.PNG", true),
        ("a-rounded.jpg", false), ("a-rounded-x.png", false), ("a-rounded-.png", false),
        ("rounded.png", false), ("a.png", false),
    ])
    func previousOutputNames(_ name: String, _ expected: Bool) {
        #expect(FileDiscovery.isPreviousOutput(URL(fileURLWithPath: "/tmp/\(name)")) == expected)
    }

    @Test func symlinkLoopsTerminate() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let sub = try temp.folder("root/sub")
        try image(sub.appendingPathComponent("pic.png"))
        try FileManager.default.createSymbolicLink(at: sub.appendingPathComponent("loop"), withDestinationURL: root)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("self"), withDestinationURL: root)

        #expect(names(FileDiscovery.discover([root])) == ["pic.png"])
    }

    @Test func symlinkedFilesAreDeduplicatedWithTheirTarget() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let original = root.appendingPathComponent("orig.png")
        try image(original)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("alias.png"), withDestinationURL: original)

        let result = FileDiscovery.discover([root])
        #expect(result.files.count == 1)
        #expect(result.duplicateCount == 1)
    }

    @Test func duplicatesAcrossInputsAndKnownItems() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let file = root.appendingPathComponent("a.png")
        try image(file)
        try image(root.appendingPathComponent("b.png"))

        let first = FileDiscovery.discover([root, file, file])
        #expect(first.files.count == 2)
        #expect(first.duplicateCount == 2)

        let known = Set(first.files.map(\.identity))
        let second = FileDiscovery.discover([root], excluding: known)
        #expect(second.files.isEmpty)
        #expect(second.duplicateCount == 2)
    }

    @Test func hardLinksAreTheSameFile() throws {
        let temp = try TempDirectory()
        let a = temp.file("a.png")
        try image(a)
        try FileManager.default.linkItem(at: a, to: temp.file("b.png"))
        #expect(FileDiscovery.discover([temp.url]).files.count == 1)
    }

    @Test func unreadableFolderIsReportedAndScanContinues() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("root")
        let locked = try temp.folder("root/locked")
        try image(locked.appendingPathComponent("secret.png"))
        try image(root.appendingPathComponent("ok.png"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let result = FileDiscovery.discover([root])
        #expect(names(result) == ["ok.png"])
        #expect(result.inaccessible.map(\.lastPathComponent) == ["locked"])
    }

    @Test func missingInputIsReported() throws {
        let temp = try TempDirectory()
        let result = FileDiscovery.discover([temp.file("ghost.png")])
        #expect(result.files.isEmpty)
        #expect(result.inaccessible.count == 1)
    }

    @Test func largeFolderIsHandled() throws {
        let temp = try TempDirectory()
        let root = try temp.folder("many")
        let data = try Data(contentsOf: Fixtures.write(Fixtures.pattern(width: 2, height: 2), to: temp.file("seed.png")))
        for i in 0..<500 { try data.write(to: root.appendingPathComponent("img\(i).png")) }
        #expect(FileDiscovery.discover([root]).files.count == 500)
    }
}

@Suite("App model")
@MainActor
final class AppModelTests {
    /// In-memory settings, so tests never read or write real preferences.
    private final class MemoryStore: SettingsStore {
        private var values: [String: Any] = [:]
        func object(forKey key: String) -> Any? { values[key] }
        func set(_ value: Any?, forKey key: String) { values[key] = value }
    }

    private func isolatedDefaults() -> SettingsStore { MemoryStore() }

    @Test func radiusDefaultsAndPersists() {
        let defaults = isolatedDefaults()
        let model = AppModel(defaults: defaults)
        #expect(model.radius == 40)
        model.setRadius(72)
        #expect(AppModel(defaults: defaults).radius == 72)
        model.setRadius(-10)
        #expect(model.radius == 0)
        model.setRadius(1_000_000)
        #expect(model.radius == AppModel.fieldRange.upperBound)
    }

    @Test func addingTheSameFilesTwiceDoesNotDuplicate() async throws {
        let temp = try TempDirectory()
        try Fixtures.write(Fixtures.pattern(width: 8, height: 8), to: temp.file("a.png"))
        try Fixtures.write(Fixtures.pattern(width: 8, height: 8), to: temp.file("b.jpg"), type: .jpeg)
        let model = AppModel(defaults: isolatedDefaults())

        await model.add([temp.url]).value
        #expect(model.items.count == 2)
        await model.add([temp.url, temp.file("a.png")]).value
        #expect(model.items.count == 2)
        #expect(model.notice?.contains("already in the queue") == true)
    }

    @Test func unreadableImagesAreQueuedAsFailures() async throws {
        let temp = try TempDirectory()
        try Data("garbage".utf8).write(to: temp.file("fake.png"))
        try Data("text".utf8).write(to: temp.file("readme.txt"))
        let model = AppModel(defaults: isolatedDefaults())

        await model.add([temp.file("fake.png"), temp.file("readme.txt")]).value
        #expect(model.items.count == 1)
        #expect(model.items.first?.error == .unreadableImage)
        #expect(model.canProcess == false)
    }

    @Test func processesQueueAndContinuesAfterFailures() async throws {
        let temp = try TempDirectory()
        let input = try temp.folder("in"), output = try temp.folder("out")
        for name in ["a.png", "b.png", "c.png"] {
            try Fixtures.write(Fixtures.pattern(width: 16, height: 16), to: input.appendingPathComponent(name))
        }
        let model = AppModel(defaults: isolatedDefaults())
        model.setOutputFolder(output)
        await model.add([input]).value
        #expect(model.queuedCount == 3)

        // Remove one source after queueing so its export fails mid-batch.
        try FileManager.default.removeItem(at: input.appendingPathComponent("b.png"))

        let task = try #require(model.process())
        #expect(model.isProcessing)
        #expect(model.canProcess == false)
        await task.value

        #expect(model.isProcessing == false)
        #expect(model.batch?.completed == 2)
        #expect(model.batch?.failed == 1)
        #expect(model.batch?.isFinished == true)
        #expect(model.batch?.outputFolders.map(\.standardizedFileURL) == [output.standardizedFileURL])
        #expect(try directoryContents(output) == ["a-rounded.png", "c-rounded.png"])
        #expect(model.items.first { $0.fileName == "b.png" }?.error == .fileMissing)
    }

    @Test func outputsNextToOriginalsAcrossFolders() async throws {
        let temp = try TempDirectory()
        let one = try temp.folder("one"), two = try temp.folder("two")
        try Fixtures.write(Fixtures.pattern(width: 8, height: 8), to: one.appendingPathComponent("x.png"))
        try Fixtures.write(Fixtures.pattern(width: 8, height: 8), to: two.appendingPathComponent("y.png"))
        let model = AppModel(defaults: isolatedDefaults())
        await model.add([one, two]).value
        await model.process()?.value

        #expect(model.batch?.outputFolders.count == 2)
        #expect(try directoryContents(one) == ["x-rounded.png", "x.png"])
        #expect(try directoryContents(two) == ["y-rounded.png", "y.png"])
    }
}
