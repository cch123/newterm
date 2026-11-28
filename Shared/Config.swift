import Foundation

/// One application known to NewTerm (auto-detected or added manually).
struct AppEntry: Codable, Identifiable, Hashable {
    var bundleID: String
    var name: String
    /// Absolute path of the .app bundle at scan time.
    var path: String
    /// Whether it appears in the Finder menus.
    var enabled: Bool
    /// Added manually by the user (not in the built-in catalog).
    var isCustom: Bool

    var id: String { bundleID }
}

/// The two menu groups. They differ in what is handed to the application:
///
///     terminal ──> one directory (a selected file resolves to its parent)
///     editor   ──> every selected item as-is (or the window's folder)
///
enum AppKind: String, CaseIterable {
    case terminal
    case editor

    var listKeyPath: WritableKeyPath<Config, [AppEntry]> {
        switch self {
        case .terminal: return \.terminals
        case .editor: return \.editors
        }
    }

    var defaultKeyPath: WritableKeyPath<Config, String?> {
        switch self {
        case .terminal: return \.defaultTerminalID
        case .editor: return \.defaultEditorID
        }
    }
}

struct Config: Codable {
    /// Both lists are in the user's chosen menu order.
    var terminals: [AppEntry] = []
    var editors: [AppEntry] = []
    var defaultTerminalID: String?
    var defaultEditorID: String?
    /// Show the editor group in Finder menus at all.
    var showEditors = true
    /// Put every NewTerm item inside a single "NewTerm" submenu.
    var groupInSubmenu = false
    /// Offer the non-default enabled apps in an "Open in Other App" submenu.
    var showOthersSubmenu = true
    var showCopyPath = true
    /// The first-launch intro has been shown and dismissed.
    var onboarded = false

    init() {}

    /// Tolerant decoding: keys added in later versions fall back to defaults.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Config()
        terminals = try container.decodeIfPresent([AppEntry].self, forKey: .terminals) ?? []
        editors = try container.decodeIfPresent([AppEntry].self, forKey: .editors) ?? []
        defaultTerminalID = try container.decodeIfPresent(String.self, forKey: .defaultTerminalID)
        defaultEditorID = try container.decodeIfPresent(String.self, forKey: .defaultEditorID)
        showEditors = try container.decodeIfPresent(Bool.self, forKey: .showEditors)
            ?? defaults.showEditors
        groupInSubmenu = try container.decodeIfPresent(Bool.self, forKey: .groupInSubmenu)
            ?? defaults.groupInSubmenu
        showOthersSubmenu = try container.decodeIfPresent(Bool.self, forKey: .showOthersSubmenu)
            ?? defaults.showOthersSubmenu
        showCopyPath = try container.decodeIfPresent(Bool.self, forKey: .showCopyPath)
            ?? defaults.showCopyPath
        onboarded = try container.decodeIfPresent(Bool.self, forKey: .onboarded)
            ?? defaults.onboarded
    }

    func apps(_ kind: AppKind) -> [AppEntry] {
        self[keyPath: kind.listKeyPath]
    }

    func enabledApps(_ kind: AppKind) -> [AppEntry] {
        apps(kind).filter(\.enabled)
    }

    /// The user's chosen default if it is still enabled, otherwise the first enabled app.
    func defaultApp(_ kind: AppKind) -> AppEntry? {
        let enabled = enabledApps(kind)
        let chosen = self[keyPath: kind.defaultKeyPath]
        return enabled.first { $0.bundleID == chosen } ?? enabled.first
    }

    /// Kinds that contribute items to Finder menus.
    var menuKinds: [AppKind] {
        showEditors ? [.terminal, .editor] : [.terminal]
    }
}

/// Persists the config as JSON. The host app writes it; the sandboxed Finder
/// extension reads it through a read-only sandbox exception.
enum ConfigStore {
    static var fileURL: URL {
        realHomeDirectory
            .appendingPathComponent("Library/Application Support/NewTerm", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    static func load() -> Config {
        guard let data = try? Data(contentsOf: fileURL),
              let config = try? JSONDecoder().decode(Config.self, from: data)
        else { return Config() }
        return config
    }

    static func save(_ config: Config) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        let url = fileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Inside a sandbox, `NSHomeDirectory()` returns the container directory,
    /// so resolve the home directory from the passwd database instead.
    private static var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }
}

/// URL contract between the Finder extension and the host app:
///
///     newterm://open?path=<abs path>[&path=...][&kind=terminal|editor&app=<bundle id>]
///
/// Without `app`, the host app uses the default terminal.
struct OpenRequest {
    static let scheme = "newterm"
    static let host = "open"
    /// `newterm://no-target`: asks the host app to tell the user that the
    /// current Finder location has no folder and nothing is selected.
    static let noTargetHost = "no-target"

    static var noTargetURL: URL? {
        URL(string: "\(scheme)://\(noTargetHost)")
    }

    static func isNoTarget(_ url: URL) -> Bool {
        url.scheme == scheme && url.host == noTargetHost
    }

    var paths: [String]
    var kind: AppKind = .terminal
    var bundleID: String?

    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = Self.host
        var items = paths.map { URLQueryItem(name: "path", value: $0) }
        if let bundleID {
            items.append(URLQueryItem(name: "kind", value: kind.rawValue))
            items.append(URLQueryItem(name: "app", value: bundleID))
        }
        components.queryItems = items
        return components.url
    }

    init(paths: [String], kind: AppKind = .terminal, bundleID: String? = nil) {
        self.paths = paths
        self.kind = kind
        self.bundleID = bundleID
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, url.host == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        // Only absolute paths: they are later passed to terminals as arguments.
        let paths = items.filter { $0.name == "path" }
            .compactMap(\.value)
            .filter { $0.hasPrefix("/") }
        guard !paths.isEmpty else { return nil }
        self.paths = paths
        self.bundleID = items.first { $0.name == "app" }?.value
        self.kind = items.first { $0.name == "kind" }?.value.flatMap(AppKind.init) ?? .terminal
    }
}

/// Picks the Chinese or English string from the user's preferred language.
func L(_ en: String, _ zh: String) -> String {
    (Locale.preferredLanguages.first ?? "en").hasPrefix("zh") ? zh : en
}
