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
    @State private var language = AppLanguage.stored()

    var body: some View {
        Form {
            Picker("Appearance:", selection: $appearance) {
                ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            Text("“System” follows the appearance set in System Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()
                .padding(.vertical, 6)

            Picker("Language:", selection: $language) {
                ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
            }
            .fixedSize()
            .onChange(of: language) { language.save() }

            if language != AppLanguage.atLaunch {
                HStack(alignment: .firstTextBaseline) {
                    Text("Restart Rounded Screenshot to use the new language.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Restart Now") { AppLanguage.relaunch() }
                        .controlSize(.small)
                }
            } else {
                Text("“System Default” follows the language order in System Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(width: 400)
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
