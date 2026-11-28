import AppKit

/// How an application is asked to open the given paths.
enum LaunchStrategy {
    /// Hand the paths to the app as documents (`open -a App path...`).
    /// Works for every terminal that declares a folder document type, and for editors.
    case openDocuments
    /// Run a binary inside `Contents/MacOS` with arguments built from the directory.
    /// Used when the CLI can reuse an already running instance.
    case exec(binary: String, arguments: (String) -> [String])
    /// Always start a new application instance with arguments.
    case newInstance(arguments: (String) -> [String])
    /// Alacritty: ask the running instance over its IPC socket to create a
    /// window; fall back to a new instance if none is running.
    case alacritty
}

/// Built-in catalog. Order here is the initial order in the settings lists.
/// Detection goes through LaunchServices by bundle identifier, so apps
/// installed outside /Applications (JetBrains Toolbox, Nix, Homebrew) are found.
enum AppCatalog {
    static let terminals: [(bundleID: String, strategy: LaunchStrategy)] = [
        ("com.apple.Terminal", .openDocuments),
        ("com.googlecode.iterm2", .openDocuments),
        ("com.mitchellh.ghostty", .openDocuments),
        ("dev.warp.Warp-Stable", .openDocuments),
        ("dev.warp.Warp-Preview", .openDocuments),
        ("com.cmuxterm.app", .openDocuments),
        ("net.kovidgoyal.kitty",
         .exec(binary: "kitty") { ["--single-instance", "--directory", $0] }),
        ("com.github.wez.wezterm",
         .exec(binary: "wezterm") { ["start", "--cwd", $0] }),
        ("org.alacritty", .alacritty),
        ("com.raphaelamorim.rio", .newInstance { ["--working-dir", $0] }),
        ("co.zeit.hyper", .openDocuments),
        ("org.tabby", .openDocuments),
    ]

    /// Editors all use `.openDocuments`.
    static let editors: [String] = [
        "com.microsoft.VSCode",
        "com.microsoft.VSCodeInsiders",
        "com.vscodium",
        "com.todesktop.230313mzl4w4u92",  // Cursor
        "com.exafunction.windsurf",
        "dev.zed.Zed",
        "dev.zed.Zed-Preview",
        "com.apple.dt.Xcode",
        "com.sublimetext.4",
        "com.panic.Nova",
        "com.barebones.bbedit",
        "com.macromates.TextMate",
        "com.coteditor.CotEditor",
        "org.vim.MacVim",
        "com.neovide.neovide",
        "org.gnu.Emacs",
        "com.jetbrains.intellij",
        "com.jetbrains.intellij.ce",
        "com.jetbrains.goland",
        "com.jetbrains.pycharm",
        "com.jetbrains.pycharm.ce",
        "com.jetbrains.WebStorm",
        "com.jetbrains.CLion",
        "com.jetbrains.rustrover",
        "com.jetbrains.PhpStorm",
        "com.jetbrains.rubymine",
        "com.google.android.studio",
        "com.apple.TextEdit",
    ]

    static func bundleIDs(_ kind: AppKind) -> [String] {
        switch kind {
        case .terminal: return terminals.map(\.bundleID)
        case .editor: return editors
        }
    }

    /// Editors and manually added apps use the generic strategy.
    static func strategy(for bundleID: String, kind: AppKind) -> LaunchStrategy {
        guard kind == .terminal else { return .openDocuments }
        return terminals.first { $0.bundleID == bundleID }?.strategy ?? .openDocuments
    }
}

enum LaunchError: LocalizedError {
    case appNotFound(String)
    case pathNotFound(String)

    var errorDescription: String? {
        switch self {
        case .appNotFound(let name):
            return L("Cannot find \(name). It may have been moved or uninstalled.",
                     "找不到 \(name)，它可能已被移动或卸载。")
        case .pathNotFound(let path):
            return L("Path does not exist: \(path)", "路径不存在：\(path)")
        }
    }
}

enum Launcher {
    /// Opens `paths` in `app`. For terminals, `paths` holds exactly one directory.
    /// Paths reach the target only as document URLs or argv elements, never
    /// through a shell or AppleScript, so file names cannot inject commands.
    /// `completion` runs on the main queue.
    static func open(paths: [String], in app: AppEntry, kind: AppKind,
                     completion: @escaping (Error?) -> Void) {
        let finish: (Error?) -> Void = { error in
            DispatchQueue.main.async { completion(error) }
        }
        guard let appURL = locate(app) else {
            return finish(LaunchError.appNotFound(app.name))
        }
        guard let directory = paths.first else { return finish(nil) }

        switch AppCatalog.strategy(for: app.bundleID, kind: kind) {
        case .openDocuments:
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.open(
                paths.map { URL(fileURLWithPath: $0) },
                withApplicationAt: appURL, configuration: configuration
            ) { _, error in finish(error) }

        case .exec(let binary, let arguments):
            do {
                // Not waited on: when no instance is running yet, this process
                // becomes the long-lived terminal itself.
                try run(appURL, binary: binary, arguments: arguments(directory))
                activateSoon(app.bundleID)
                finish(nil)
            } catch {
                finish(error)
            }

        case .newInstance(let arguments):
            openNewInstance(appURL, arguments: arguments(directory), finish: finish)

        case .alacritty:
            DispatchQueue.global(qos: .userInitiated).async {
                let ipcArguments = ["msg", "create-window", "--working-directory", directory]
                if let process = try? run(appURL, binary: "alacritty", arguments: ipcArguments) {
                    process.waitUntilExit()
                    if process.terminationStatus == 0 {
                        activateSoon(app.bundleID)
                        return finish(nil)
                    }
                }
                openNewInstance(
                    appURL, arguments: ["--working-directory", directory], finish: finish)
            }
        }
    }

    /// Prefers the path recorded at scan time; falls back to LaunchServices.
    static func locate(_ app: AppEntry) -> URL? {
        if FileManager.default.fileExists(atPath: app.path) {
            return URL(fileURLWithPath: app.path, isDirectory: true)
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
    }

    @discardableResult
    private static func run(_ appURL: URL, binary: String, arguments: [String]) throws -> Process {
        let process = Process()
        process.executableURL = appURL.appendingPathComponent("Contents/MacOS/\(binary)")
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process
    }

    private static func openNewInstance(_ appURL: URL, arguments: [String],
                                        finish: @escaping (Error?) -> Void) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = true
        configuration.arguments = arguments
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
            finish(error)
        }
    }

    /// CLI-driven launches do not bring the terminal to the foreground themselves.
    private static func activateSoon(_ bundleID: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first?.activate(options: [.activateAllWindows])
        }
    }
}
