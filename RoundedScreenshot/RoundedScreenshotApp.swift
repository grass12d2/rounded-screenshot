import SwiftUI

@main
struct RoundedScreenshotApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var model = AppModel()
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system

    init() {
        _ = AppLanguage.atLaunch
    }

    var body: some Scene {
        Window(AppInfo.name, id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 720, minHeight: 460)
                .onAppear { appearance.apply() }
                .onChange(of: appearance) { appearance.apply() }
        }
        .defaultSize(width: 1040, height: 680)
        .commands { AppCommands(model: model) }

        Window("About \(AppInfo.name)", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)
        .withoutStateRestoration()

        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About \(AppInfo.name)") { openWindow(id: "about") }
        }

        CommandGroup(replacing: .newItem) {
            Button("Add Images…") { model.presentAddImages() }
                .keyboardShortcut("o")
            Button("Add Folder…") { model.presentAddFolder() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Divider()
            Button("Choose Output Folder…") { model.chooseOutputFolder() }
                .keyboardShortcut("o", modifiers: [.command, .option])
                .disabled(model.isProcessing)
            Button("Save Next to Originals") { model.setOutputFolder(nil) }
                .disabled(model.isProcessing || model.outputFolder == nil)
        }

        CommandMenu("Queue") {
            Button("Process") { model.process() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.canProcess)
            Button("Stop") { model.stop() }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(!model.isProcessing)
            Divider()
            Button("Retry Failed") { model.retryFailed() }
                .disabled(model.failedCount == 0)
            Button("Remove Selected") { model.removeSelected() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(model.selection.isEmpty)
            Button("Clear Completed") { model.clearCompleted() }
                .disabled(!model.items.contains { $0.outputURL != nil })
            Button("Clear Queue") { model.clearQueue() }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(!model.canClear)
        }

        CommandGroup(replacing: .help) {
            Link("\(AppInfo.name) on GitHub", destination: AppInfo.repositoryURL)
        }
    }
}

private extension Scene {
    /// Keeps the About window from reopening at launch (macOS 15 and later).
    func withoutStateRestoration() -> some Scene {
        if #available(macOS 15, *) {
            return restorationBehavior(.disabled)
        } else {
            return self
        }
    }
}
