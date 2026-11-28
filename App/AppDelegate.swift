import AppKit
import os
import SwiftUI

/// Two launch modes:
///
///     launched by Finder/Dock/Spotlight ──> show settings window
///     launched by newterm:// URL        ──> open terminal ──> quit (if no window)
///
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private var window: NSWindow?
    private var handledURL = false

    private static let log = Logger(subsystem: "io.github.cch123.NewTerm", category: "App")
    private static var noTargetMessage: String {
        L("This action is not available in this location.", "此位置无法执行该操作。")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The Apple event that launched the process is still current here:
        // kAEGetURL for a URL launch, kAEOpenApplication for a normal launch.
        let launchEvent = NSAppleEventManager.shared().currentAppleEvent
        let launchedByURL = handledURL || launchEvent?.eventID == AEEventID(kAEGetURL)
        if !launchedByURL {
            showSettings()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        handledURL = true
        for url in urls {
            handle(url)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - URL handling

    private func handle(_ url: URL) {
        Self.log.notice("request received, host=\(url.host ?? "-", privacy: .public)")
        if OpenRequest.isNoTarget(url) {
            return fail(Self.noTargetMessage)
        }
        // A request without any absolute path must not fail silently.
        guard let request = OpenRequest(url: url) else { return fail(Self.noTargetMessage) }

        if store.config.terminals.isEmpty && store.config.editors.isEmpty {
            store.rescan()  // Extension used before the settings window was ever opened.
        }
        let config = store.config
        let requested = request.bundleID.flatMap { id in
            config.apps(request.kind).first { $0.bundleID == id }
        }
        guard let app = requested ?? config.defaultApp(request.kind) else {
            return fail(L("No app is enabled. Open NewTerm to choose one.",
                          "没有已启用的应用，请打开 NewTerm 进行选择。"))
        }

        let fileManager = FileManager.default
        var paths = request.paths.filter { fileManager.fileExists(atPath: $0) }
        guard let first = paths.first else {
            return fail(LaunchError.pathNotFound(request.paths[0]).localizedDescription)
        }
        if request.kind == .terminal {
            // A terminal takes one directory; a selected file resolves to its parent.
            var isDirectory: ObjCBool = false
            fileManager.fileExists(atPath: first, isDirectory: &isDirectory)
            paths = [isDirectory.boolValue ? first : (first as NSString).deletingLastPathComponent]
        }

        Launcher.open(paths: paths, in: app, kind: request.kind) { [weak self] error in
            Self.log.notice("launch finished, app=\(app.bundleID, privacy: .public) error=\(error?.localizedDescription ?? "none", privacy: .public)")
            if let error {
                self?.fail(error.localizedDescription)
            } else {
                // Leave time for the deferred activation of CLI-driven terminals.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self?.quitIfHeadless()
                }
            }
        }
    }

    private func fail(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "NewTerm"
        alert.informativeText = message
        alert.runModal()
        quitIfHeadless()
    }

    private func quitIfHeadless() {
        if window?.isVisible != true {
            NSApp.terminate(nil)
        }
    }

    // MARK: - Settings window

    private func showSettings() {
        store.rescan()
        NSApp.setActivationPolicy(.regular)
        if NSApp.mainMenu == nil {
            NSApp.mainMenu = makeMainMenu()
        }
        if window == nil {
            let window = NSWindow(
                contentRect: .zero,
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "NewTerm"
            // The content draws its own header under a transparent title bar.
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(red: 0.065, green: 0.072, blue: 0.095, alpha: 1)
            window.isReleasedWhenClosed = false
            let hosting = NSHostingController(rootView: SettingsView(store: store))
            // The content extends under the title bar and fills a window of fixed
            // size; the hosting controller must not add the title bar inset on top.
            hosting.sizingOptions = []
            window.contentViewController = hosting
            window.setContentSize(SettingsView.windowSize)
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: L("Quit NewTerm", "退出 NewTerm"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window", "窗口"))
        windowMenu.addItem(
            withTitle: L("Close", "关闭"),
            action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)

        return mainMenu
    }
}
