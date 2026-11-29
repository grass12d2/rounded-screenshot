import AppKit
import Foundation

enum AppInfo {
    static let name = "Rounded Screenshot"
    static let developer = "Grass"
    static let repositoryURL = URL(string: "https://github.com/grass12d2/rounded-screenshot.git")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

/// Optional in-app appearance override. `.system` follows macOS.
enum AppearancePreference: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }

    @MainActor
    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// In-app language override, stored as the app's own `AppleLanguages` default.
/// macOS reads it at launch, so a change takes effect after the app restarts.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system = ""
    case english = "en"
    case russian = "ru"
    case simplifiedChinese = "zh-Hans"
    case vietnamese = "vi"

    private static let key = "AppleLanguages"

    /// The language this process launched with. Read once at startup, before any change is saved.
    static let atLaunch = stored()

    var id: String { rawValue }

    /// Languages are listed by their own name so they can be found from any language.
    var title: String {
        switch self {
        case .system: String(localized: "System Default")
        case .english: "English"
        case .russian: "Русский"
        case .simplifiedChinese: "简体中文"
        case .vietnamese: "Tiếng Việt"
        }
    }

    /// The override stored in the app's own defaults domain, ignoring the global macOS list.
    static func stored(in defaults: UserDefaults = .standard) -> AppLanguage {
        guard let domain = Bundle.main.bundleIdentifier,
              let codes = defaults.persistentDomain(forName: domain)?[key] as? [String],
              let first = codes.first else { return .system }
        return AppLanguage(rawValue: first) ?? .system
    }

    func save(in defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set([rawValue], forKey: Self.key)
        }
    }

    /// Opens a new instance of the app, then quits this one.
    @MainActor
    static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
