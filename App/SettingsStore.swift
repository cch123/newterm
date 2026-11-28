import AppKit

/// Owns the config, persists every change, and scans for installed apps.
final class SettingsStore: ObservableObject {
    @Published var config: Config {
        didSet { ConfigStore.save(config) }
    }

    init() {
        config = ConfigStore.load()
    }

    /// Re-detects catalog apps for both kinds.
    func rescan() {
        var updated = config
        for kind in AppKind.allCases {
            updated[keyPath: kind.listKeyPath] = Self.merge(
                existing: config.apps(kind), catalog: AppCatalog.bundleIDs(kind))
        }
        config = updated
    }

    /// Keeps existing entries in the user's order (dropping uninstalled ones,
    /// refreshing name and path), then appends newly detected catalog apps.
    private static func merge(existing: [AppEntry], catalog: [String]) -> [AppEntry] {
        var result: [AppEntry] = []

        for var entry in existing {
            if entry.isCustom {
                guard FileManager.default.fileExists(atPath: entry.path) else { continue }
            } else {
                guard let url = NSWorkspace.shared.urlForApplication(
                    withBundleIdentifier: entry.bundleID) else { continue }
                entry.name = displayName(of: url)
                entry.path = url.path
            }
            result.append(entry)
        }

        for bundleID in catalog where !result.contains(where: { $0.bundleID == bundleID }) {
            guard let url = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: bundleID) else { continue }
            result.append(AppEntry(
                bundleID: bundleID, name: displayName(of: url), path: url.path,
                enabled: true, isCustom: false))
        }
        return result
    }

    /// Adds an arbitrary .app chosen by the user; it is launched with the
    /// generic "open documents with app" strategy.
    func addCustomApp(at url: URL, kind: AppKind) {
        guard let bundleID = Bundle(url: url)?.bundleIdentifier,
              !config.apps(kind).contains(where: { $0.bundleID == bundleID }) else { return }
        config[keyPath: kind.listKeyPath].append(AppEntry(
            bundleID: bundleID, name: Self.displayName(of: url), path: url.path,
            enabled: true, isCustom: true))
    }

    func remove(_ entry: AppEntry, kind: AppKind) {
        config[keyPath: kind.listKeyPath].removeAll { $0.bundleID == entry.bundleID }
    }

    func move(kind: AppKind, fromOffsets source: IndexSet, toOffset destination: Int) {
        config[keyPath: kind.listKeyPath].move(fromOffsets: source, toOffset: destination)
    }

    private static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
