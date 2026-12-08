import AppKit
import Foundation
import MeltCore

extension Bundle {
    /// MeltApp's resources. See `Bundle.appResources(target:)`.
    static let resources = Bundle.appResources(target: "MeltApp") ?? .module
}

/// Looks up a string in the app's translations.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    let format = NSLocalizedString(key, bundle: .resources, comment: "")
    return arguments.isEmpty ? format : String(format: format, locale: AppLanguage.locale, arguments: arguments)
}

/// The app name (e.g. ClaudeMelt), from Info.plist.
enum AppInfo {
    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ProcessInfo.processInfo.processName
    }
}

/// The display language. The config value is copied to the standard per-app AppleLanguages default.
enum AppLanguage: String, CaseIterable, Identifiable {
    // Order in Settings: the development language (English) first.
    case system
    case en
    case ja

    var id: String { rawValue }

    private static let key = "AppleLanguages"

    func apply() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: Self.key)
        } else {
            UserDefaults.standard.set([rawValue], forKey: Self.key)
        }
    }

    /// The name shown in Settings, written in the language itself (日本語 / English).
    var displayName: String {
        switch self {
        case .system:
            return L("settings.language.system")
        case .en, .ja:
            return Locale(identifier: rawValue).localizedString(forLanguageCode: rawValue) ?? rawValue
        }
    }

    /// A locale with the UI language and the system's regional formats.
    static let locale: Locale = {
        let language = Bundle.resources.preferredLocalizations.first ?? "en"
        var components = Locale.Components(locale: .current)
        components.languageComponents = Locale.Language.Components(identifier: language)
        return Locale(components: components)
    }()

    /// Relaunches the app.
    static func relaunch() {
        let path = Bundle.main.bundlePath
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", path]
        try? process.run()
        NSApp.terminate(nil)
    }
}
