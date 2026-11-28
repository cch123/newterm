import AppKit

/// Restarts Finder so it reloads its Finder Sync extensions.
///
///     ask Finder to quit ──> wait (up to 5 s) ──> force quit if still running
///                                  │
///                                  ▼
///                           launch Finder again
///
/// A regular quit is used first so Finder can finish or cancel file
/// operations itself, unlike `killall Finder`.
enum FinderRestarter {
    private static let bundleID = "com.apple.finder"
    private static let finderURL = URL(
        fileURLWithPath: "/System/Library/CoreServices/Finder.app", isDirectory: true)

    /// `completion` runs on the main queue once Finder has been relaunched.
    static func restart(completion: @escaping () -> Void) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        running.forEach { $0.terminate() }
        waitForExit(of: running, deadline: Date().addingTimeInterval(5)) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.openApplication(at: finderURL, configuration: configuration) { _, _ in
                DispatchQueue.main.async(execute: completion)
            }
        }
    }

    private static func waitForExit(of apps: [NSRunningApplication], deadline: Date,
                                    then next: @escaping () -> Void) {
        let alive = apps.filter { !$0.isTerminated }
        if alive.isEmpty {
            return next()
        }
        if Date() >= deadline {
            alive.forEach { $0.forceTerminate() }
            // launchd may relaunch Finder after a forced exit; opening it again is harmless.
            return DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: next)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            waitForExit(of: alive, deadline: deadline, then: next)
        }
    }
}
