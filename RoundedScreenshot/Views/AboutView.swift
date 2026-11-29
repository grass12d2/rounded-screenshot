import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)

            Text(AppInfo.name)
                .font(.title2.weight(.semibold))
            Text("Version \(AppInfo.version)")
                .foregroundStyle(.secondary)
            Text("Developed by \(AppInfo.developer)")
                .foregroundStyle(.secondary)

            Link(destination: AppInfo.repositoryURL) {
                Label("GitHub Repository", systemImage: "arrow.up.right.square")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.link)
            .linkPointer()
            .padding(.top, 6)
            .help(AppInfo.repositoryURL.absoluteString)

            Text("All processing happens locally on your Mac.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(.horizontal, 40)
        .padding(.top, 28)
        .padding(.bottom, 24)
        .frame(width: 340)
    }
}

struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system

    var body: some View {
        Form {
            Picker("Appearance:", selection: $appearance) {
                ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            Text("“System” follows the appearance set in System Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 380)
    }
}

private extension View {
    /// Pointing-hand cursor on hover (macOS 15 and later).
    @ViewBuilder
    func linkPointer() -> some View {
        if #available(macOS 15, *) {
            pointerStyle(.link)
        } else {
            self
        }
    }
}
