import Cocoa
import FinderSync
import os

/// Adds "Open in <app>" and "Copy Path" to Finder's context menus and toolbar.
///
/// The extension is sandboxed and cannot launch apps with arguments, so it
/// forwards open requests to the host app through the `newterm://` URL scheme.
///
/// Context menu layout (each part is optional, see `Config`):
///
///     Open in <default terminal>
///     Open in <default editor>
///     Open in Other App ▸  other terminals / other editors
///     Copy Path
///
final class FinderSync: FIFinderSync {
    /// Diagnostics: `log stream --predicate 'subsystem == "io.github.cch123.NewTerm"'`.
    /// Full paths are logged as private; only their shape is public.
    private static let log = Logger(subsystem: "io.github.cch123.NewTerm", category: "FinderSync")

    /// Apps referenced by menu item tags of the last built menu.
    /// Finder only preserves `title`, `image`, `tag` and `action` of menu items.
    private var menuApps: [(app: AppEntry, kind: AppKind)] = []
    private var lastMenuKind: FIMenuKind = .contextualMenuForContainer

    /// Config cache, invalidated by the file's modification date.
    private var cachedConfig = Config()
    private var configModified: Date?
    /// 16pt menu icons keyed by app path. Menu items are serialized to Finder
    /// over XPC on every menu request, and a full app icon carries dozens of
    /// bitmap representations (tens of MB each), so only a single small bitmap
    /// is kept.
    private var iconCache: [String: NSImage] = [:]

    override init() {
        super.init()
        _ = currentConfig()  // Warm the caches before the first menu request.
        updateObservedDirectories()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.addObserver(
                self, selector: #selector(volumesChanged(_:)), name: name, object: nil)
        }
    }

    @objc private func volumesChanged(_ notification: Notification) {
        updateObservedDirectories()
    }

    /// Observe the boot volume and every mounted volume so the menu is
    /// available in all Finder locations.
    private func updateObservedDirectories() {
        var urls: Set<URL> = [URL(fileURLWithPath: "/", isDirectory: true)]
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        urls.formUnion(volumes)
        FIFinderSyncController.default().directoryURLs = urls
    }

    // MARK: - Toolbar item

    override var toolbarItemName: String { "NewTerm" }

    override var toolbarItemToolTip: String {
        L("Open the current folder in a terminal or editor", "在终端或编辑器中打开当前文件夹")
    }

    override var toolbarItemImage: NSImage {
        Self.promptImage(pointSize: 18)
    }

    /// Template image of a shell prompt (`>_`), drawn as vectors so it stays
    /// sharp at any scale and follows the toolbar's light/dark tint.
    private static func promptImage(pointSize: CGFloat) -> NSImage {
        let size = NSSize(width: pointSize, height: pointSize)
        let image = NSImage(size: size, flipped: false) { rect in
            let unit = rect.width / 18
            let path = NSBezierPath()
            path.lineWidth = 1.7 * unit
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            // Chevron ">"
            path.move(to: NSPoint(x: 3 * unit, y: 13.5 * unit))
            path.line(to: NSPoint(x: 8.5 * unit, y: 9 * unit))
            path.line(to: NSPoint(x: 3 * unit, y: 4.5 * unit))
            // Cursor "_"
            path.move(to: NSPoint(x: 10 * unit, y: 4.5 * unit))
            path.line(to: NSPoint(x: 15.5 * unit, y: 4.5 * unit))
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Caches

    private func currentConfig() -> Config {
        let attributes = try? FileManager.default.attributesOfItem(atPath: ConfigStore.fileURL.path)
        let modified = attributes?[.modificationDate] as? Date
        if modified == nil || modified != configModified {
            cachedConfig = ConfigStore.load()
            configModified = modified
            for kind in AppKind.allCases {
                cachedConfig.enabledApps(kind).forEach { _ = menuIcon(forAppAt: $0.path) }
            }
        }
        return cachedConfig
    }

    private func menuIcon(forAppAt path: String) -> NSImage {
        if let cached = iconCache[path] {
            return cached
        }
        let size = NSSize(width: 16, height: 16)
        let icon = NSImage(size: size)
        // One 32x32 px bitmap: 16pt at 2x.
        if let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            bitmap.size = size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(origin: .zero, size: size))
            NSGraphicsContext.restoreGraphicsState()
            icon.addRepresentation(bitmap)
        }
        iconCache[path] = icon
        return icon
    }

    // MARK: - Menus

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind != .contextualMenuForSidebar else { return nil }
        lastMenuKind = menuKind
        Self.log.notice("menu requested, kind=\(menuKind.rawValue, privacy: .public)")

        let config = currentConfig()
        menuApps = []
        var items: [NSMenuItem] = []

        if menuKind == .toolbarItemMenu {
            // A toolbar click always shows a menu, so list every app flat.
            for kind in config.menuKinds {
                let group = config.enabledApps(kind).map { makeItem($0, kind: kind) }
                appendGroup(group, to: &items)
            }
        } else {
            var others: [NSMenuItem] = []
            for kind in config.menuKinds {
                guard let defaultApp = config.defaultApp(kind) else { continue }
                items.append(makeItem(defaultApp, kind: kind))
                let group = config.enabledApps(kind)
                    .filter { $0 != defaultApp }
                    .map { makeItem($0, kind: kind) }
                appendGroup(group, to: &others)
            }
            if config.showOthersSubmenu, !others.isEmpty {
                items.append(makeSubmenuItem(
                    title: L("Open in Other App", "用其他应用打开"), image: nil, items: others))
            }
        }

        if items.isEmpty {
            // No config yet: the host app scans and picks a terminal itself.
            items.append(makeItem(
                title: L("Open Terminal Here", "在此处打开终端"),
                action: #selector(openApp(_:)), tag: -1))
        }

        if config.showCopyPath {
            if menuKind == .toolbarItemMenu {
                items.append(.separator())
            }
            let copyItem = makeItem(
                title: L("Copy Path", "拷贝路径"), action: #selector(copyPath(_:)), tag: 0)
            copyItem.image = symbol("doc.on.doc")
            items.append(copyItem)
        }

        let menu = NSMenu(title: "")
        if config.groupInSubmenu, menuKind != .toolbarItemMenu {
            menu.addItem(makeSubmenuItem(
                title: "NewTerm", image: Self.promptImage(pointSize: 16), items: items))
        } else {
            items.forEach(menu.addItem)
        }
        return menu
    }

    /// Appends `group`, separated from any preceding group.
    private func appendGroup(_ group: [NSMenuItem], to items: inout [NSMenuItem]) {
        guard !group.isEmpty else { return }
        if !items.isEmpty {
            items.append(.separator())
        }
        items.append(contentsOf: group)
    }

    private func makeItem(_ app: AppEntry, kind: AppKind) -> NSMenuItem {
        menuApps.append((app, kind))
        let item = makeItem(
            title: L("Open in \(app.name)", "在 \(app.name) 中打开"),
            action: #selector(openApp(_:)), tag: menuApps.count - 1)
        item.image = menuIcon(forAppAt: app.path)
        return item
    }

    private func makeItem(title: String, action: Selector, tag: Int) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        return item
    }

    private func makeSubmenuItem(title: String, image: NSImage?, items: [NSMenuItem]) -> NSMenuItem {
        let submenu = NSMenu(title: "")
        items.forEach(submenu.addItem)
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = image
        parent.submenu = submenu
        return parent
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    // MARK: - Actions

    @objc private func openApp(_ sender: AnyObject?) {
        let paths = targetItems().map(\.path)
        let tag = (sender as? NSMenuItem)?.tag ?? -1
        Self.log.notice("open chosen, tag=\(tag, privacy: .public) targets=\(paths.count, privacy: .public)")
        guard !paths.isEmpty else { return reportNoTarget() }
        var request = OpenRequest(paths: paths)
        if menuApps.indices.contains(tag) {
            request.kind = menuApps[tag].kind
            request.bundleID = menuApps[tag].app.bundleID
        }
        if let url = request.url {
            NSWorkspace.shared.open(url)
        }
    }

    /// Virtual locations such as Recents have no folder of their own. The
    /// extension has no UI of its own, so the host app shows the alert.
    private func reportNoTarget() {
        if let url = OpenRequest.noTargetURL {
            NSWorkspace.shared.open(url)
        }
    }

    /// Copies the POSIX paths of the target items, one per line.
    @objc private func copyPath(_ sender: AnyObject?) {
        let paths = targetItems().map(\.path)
        guard !paths.isEmpty else { return reportNoTarget() }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths.joined(separator: "\n"), forType: .string)
    }

    /// Resolution order (first non-empty wins):
    ///
    ///     menu on selected items      ──> selection, then window folder
    ///     window background / toolbar ──> window folder, then selection
    ///
    /// The fallback covers virtual locations such as Recents, where the
    /// window has no folder but selected items still have real paths.
    private func targetItems() -> [URL] {
        let controller = FIFinderSyncController.default()
        let selection = controller.selectedItemURLs() ?? []
        let window = controller.targetedURL()
        Self.log.notice("""
            target window=\(window?.path ?? "nil", privacy: .private(mask: .hash)) \
            scheme=\(window?.scheme ?? "-", privacy: .public) \
            ext=\(window?.pathExtension ?? "-", privacy: .public) \
            virtual=\(window.map(Self.isVirtualLocation) ?? false, privacy: .public) \
            selection=\(selection.count, privacy: .public)
            """)
        let folder = window.flatMap { Self.isVirtualLocation($0) ? nil : [$0] } ?? []
        let ordered = lastMenuKind == .contextualMenuForItems
            ? [selection, folder] : [folder, selection]
        return ordered.first { !$0.isEmpty } ?? []
    }

    /// Smart folders such as Recents are not browsable folders: Finder reports
    /// them with a URL that is not an absolute file path, or as a saved-search
    /// bundle (for the built-in ones, inside Finder.app).
    private static func isVirtualLocation(_ url: URL) -> Bool {
        !url.isFileURL
            || !url.path.hasPrefix("/")
            || ["cannedSearch", "savedSearch"].contains(url.pathExtension)
            || url.path.hasPrefix("/System/Library/CoreServices/Finder.app/")
    }
}
