import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var isDropTargeted = false
    @State private var showInspector = true

    var body: some View {
        Group {
            if model.items.isEmpty {
                DropZoneView(isTargeted: isDropTargeted)
            } else {
                QueueListView()
                    .overlay {
                        if isDropTargeted {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 2)
                                .background(Color.accentColor.opacity(0.05), in: .rect(cornerRadius: 10))
                                .padding(6)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            model.add(files)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .safeAreaInset(edge: .bottom, spacing: 0) { StatusBarView() }
        .inspector(isPresented: $showInspector) {
            InspectorView()
                .inspectorColumnWidth(min: 290, ideal: 330, max: 460)
        }
        .navigationTitle(AppInfo.name)
        .navigationSubtitle(subtitle)
        .toolbar { toolbarContent }
    }

    private var subtitle: String {
        let count = model.items.count
        return count == 0 ? "" : String(localized: "\(count) images")
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button("Add Images", systemImage: "photo.badge.plus") { model.presentAddImages() }
                .help("Add images to the queue (⌘O)")
            Button("Add Folder", systemImage: "folder.badge.plus") { model.presentAddFolder() }
                .help("Add all supported images in a folder and its subfolders (⇧⌘O)")
        }

        ToolbarItem(placement: .primaryAction) {
            Button("Clear Queue", systemImage: "trash") { model.clearQueue() }
                .help("Remove all images from the queue (⇧⌘⌫)")
                .disabled(!model.canClear)
        }

        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }

        ToolbarItem(placement: .primaryAction) {
            if model.isProcessing {
                Button("Stop", systemImage: "stop.fill") { model.stop() }
                    .help("Stop after the current image (⌘.)")
            } else {
                Button("Process", systemImage: "wand.and.sparkles") { model.process() }
                    .prominentButtonStyle()
                    .help(model.canProcess
                        ? String(localized: "Round the corners of all queued images (⌘↩)")
                        : String(localized: "Add images to the queue to process them"))
                    .disabled(!model.canProcess)
            }
        }

        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }

        ToolbarItem(placement: .primaryAction) {
            Button("Inspector", systemImage: "sidebar.trailing") { showInspector.toggle() }
                .help(showInspector ? String(localized: "Hide preview and settings") : String(localized: "Show preview and settings"))
        }
    }
}

private extension View {
    /// Liquid Glass prominent style on macOS 26 and later; the classic prominent style before that.
    @ViewBuilder
    func prominentButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}
