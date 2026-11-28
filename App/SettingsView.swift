import FinderSync
import SwiftUI
import UniformTypeIdentifiers

/// Visual language shared with the app icon: dark slate, green prompt.
enum Theme {
    static let accent = Color(red: 0.30, green: 0.87, blue: 0.56)
    static let warning = Color(red: 1.0, green: 0.72, blue: 0.30)
    static let backgroundTop = Color(red: 0.125, green: 0.14, blue: 0.185)
    static let backgroundBottom = Color(red: 0.065, green: 0.072, blue: 0.095)
    static let surface = Color.white.opacity(0.05)
    static let surfaceHover = Color.white.opacity(0.085)
    static let stroke = Color.white.opacity(0.09)
    static let dim = Color.white.opacity(0.5)
    static let menuSelection = Color(red: 0.16, green: 0.47, blue: 0.96)

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Layout:
///
///     ┌ header: prompt wordmark ─────────── Finder status / actions ┐
///     ├ live preview of the Finder menu ─┬─ panes: terminals,       ┤
///     │ (follows every setting change)   │  editors, menu options   │
///     └──────────────────────────────────┴──────────────────────────┘
///
struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var extensionEnabled = FIFinderSyncController.isExtensionEnabled
    @State private var isWorking = false
    @State private var pane: Pane = .terminals
    @State private var scanMode: ScanMode?
    @Namespace private var paneSelection

    static let windowSize = CGSize(width: 860, height: 580)

    enum Pane: CaseIterable {
        case terminals, editors, menu
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.stroke).frame(height: 1)
            HStack(spacing: 0) {
                PreviewColumn(config: store.config)
                    .frame(width: 310)
                Rectangle().fill(Theme.stroke).frame(width: 1)
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Backdrop())
        .overlay {
            if let scanMode {
                ScanView(
                    mode: scanMode,
                    config: store.config,
                    extensionEnabled: extensionEnabled,
                    primaryAction: {
                        let needsSetup = !extensionEnabled
                        dismissScan()
                        if needsSetup {
                            addToFinder()
                        }
                    },
                    dismiss: dismissScan)
                    .transition(.opacity)
            }
        }
        .onAppear {
            if !store.config.onboarded {
                scanMode = .intro
            }
        }
        // The header shares the row of the window's traffic lights.
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in
            extensionEnabled = FIFinderSyncController.isExtensionEnabled
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.25)) { scanMode = .intro }
            } label: {
                HStack(spacing: 7) {
                    Text("❯").foregroundStyle(Theme.accent)
                    Text("newterm").foregroundStyle(.white)
                    BlinkingCursor()
                }
                .font(Theme.mono(15, weight: .semibold))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Replay the intro", "重播引导动画"))

            Spacer()

            if isWorking {
                ProgressView().controlSize(.small)
            }
            StatusPill(
                color: extensionEnabled ? Theme.accent : Theme.warning,
                text: extensionEnabled
                    ? L("Connected to Finder", "已接入 Finder")
                    : L("Not added to Finder yet", "尚未添加到 Finder"))

            if extensionEnabled {
                Button(L("Restart Finder", "重启 Finder")) {
                    if confirmFinderRestart(enabling: false) {
                        restartFinder()
                    }
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(isWorking)
                .help(L("Restart Finder if the menu items do not appear.",
                        "没看到菜单项时，重新启动 Finder。"))
                Button {
                    FIFinderSyncController.showExtensionManagementInterface()
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(GhostButtonStyle())
                .help(L("Extension Settings…", "扩展设置…"))
            } else {
                Button(L("Add to Finder", "添加到 Finder")) { addToFinder() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(isWorking)
            }
        }
        // Leading inset keeps clear of the window's traffic lights.
        .padding(.leading, 84)
        .padding(.trailing, 14)
        .frame(height: 44)
    }

    // MARK: - Content

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            paneSwitcher
            switch pane {
            case .terminals: AppListPane(store: store, kind: .terminal, rescan: rescan)
            case .editors: AppListPane(store: store, kind: .editor, rescan: rescan)
            case .menu: MenuPane(store: store)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var paneSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(Pane.allCases, id: \.self) { item in
                let selected = item == pane
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { pane = item }
                } label: {
                    HStack(spacing: 6) {
                        Text(title(of: item))
                        if let count = count(of: item) {
                            Text("\(count)")
                                .font(Theme.mono(11, weight: .medium))
                                .opacity(0.65)
                        }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.black : Color.white.opacity(0.72))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background {
                        if selected {
                            Capsule().fill(Theme.accent)
                                .matchedGeometryEffect(id: "pane", in: paneSelection)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }

    private func title(of pane: Pane) -> String {
        switch pane {
        case .terminals: return L("Terminals", "终端")
        case .editors: return L("Editors & Apps", "编辑器与应用")
        case .menu: return L("Menu", "菜单")
        }
    }

    private func count(of pane: Pane) -> Int? {
        switch pane {
        case .terminals: return store.config.enabledApps(.terminal).count
        case .editors: return store.config.enabledApps(.editor).count
        case .menu: return nil
        }
    }

    private func dismissScan() {
        store.config.onboarded = true
        withAnimation(.easeOut(duration: 0.35)) { scanMode = nil }
    }

    /// Re-detects installed apps and replays the scan sequence, marking what is new.
    private func rescan() {
        let before = Set((store.config.terminals + store.config.editors).map(\.bundleID))
        store.rescan()
        let after = (store.config.terminals + store.config.editors).map(\.bundleID)
        withAnimation(.easeOut(duration: 0.25)) {
            scanMode = .rescan(newBundleIDs: Set(after).subtracting(before))
        }
    }

    // MARK: - Finder integration

    /// "Add to Finder": enable the extension, then restart Finder so the
    /// context menu items and the toolbar item show up immediately.
    ///
    ///     confirm ──> pluginkit -e use ──> enabled? ──no──> open System Settings
    ///                                         │yes
    ///                                         ▼
    ///                                   restart Finder
    ///
    private func addToFinder() {
        guard confirmFinderRestart(enabling: true) else { return }
        isWorking = true
        let extensionID = (Bundle.main.bundleIdentifier ?? "") + ".FinderSync"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        // The same election the switch in System Settings records.
        process.arguments = ["-e", "use", "-i", extensionID]
        process.terminationHandler = { _ in
            // The election takes a moment to be reflected by FinderSync.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                extensionEnabled = FIFinderSyncController.isExtensionEnabled
                if extensionEnabled {
                    restartFinder()
                } else {
                    isWorking = false
                    FIFinderSyncController.showExtensionManagementInterface()
                }
            }
        }
        do {
            try process.run()
        } catch {
            isWorking = false
            FIFinderSyncController.showExtensionManagementInterface()
        }
    }

    private func restartFinder() {
        isWorking = true
        FinderRestarter.restart {
            isWorking = false
            extensionEnabled = FIFinderSyncController.isExtensionEnabled
        }
    }

    private func confirmFinderRestart(enabling: Bool) -> Bool {
        let alert = NSAlert()
        alert.messageText = enabling
            ? L("Add NewTerm to Finder?", "将 NewTerm 添加到 Finder？")
            : L("Restart Finder?", "重新启动 Finder？")
        alert.informativeText = enabling
            ? L("NewTerm will enable its Finder extension and restart Finder. Open Finder windows will close, and file operations in progress may be interrupted.",
                "NewTerm 将启用 Finder 扩展并重新启动 Finder。已打开的 Finder 窗口会关闭，进行中的文件操作可能被中断。")
            : L("Open Finder windows will close, and file operations in progress may be interrupted.",
                "已打开的 Finder 窗口会关闭，进行中的文件操作可能被中断。")
        alert.addButton(withTitle: enabling
            ? L("Add and Restart Finder", "添加并重新启动 Finder")
            : L("Restart Finder", "重新启动 Finder"))
        alert.addButton(withTitle: L("Cancel", "取消"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}

// MARK: - Scan sequence

/// Why the scan sequence is shown.
enum ScanMode: Equatable {
    /// First launch (or replayed from the wordmark): ends with a call to action.
    case intro
    /// The Rescan button: marks newly found apps and closes by itself.
    case rescan(newBundleIDs: Set<String>)
}

/// Stages what the app does on its own: scan the Mac and list what it found.
///
///     stage 0  the command is typed at the prompt
///     stage 1  scanning line
///     stage 2  detected apps appear one by one
///     stage 3  summary; intro ──> actions, rescan ──> closes after a moment
///
private struct ScanView: View {
    let mode: ScanMode
    let config: Config
    let extensionEnabled: Bool
    let primaryAction: () -> Void
    let dismiss: () -> Void

    @State private var typed = ""
    @State private var stage = 0
    @State private var revealed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var apps: [AppEntry] { config.terminals + config.editors }

    private var newBundleIDs: Set<String> {
        if case .rescan(let ids) = mode { return ids }
        return []
    }

    private var isIntro: Bool { mode == .intro }

    var body: some View {
        ZStack {
            Backdrop()

            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    Text("❯").foregroundStyle(Theme.accent)
                    Text(typed).foregroundStyle(.white)
                    BlinkingCursor(width: 14, height: 30)
                }
                .font(Theme.mono(30, weight: .bold))

                if stage >= 1 {
                    HStack(spacing: 8) {
                        Text(L("scanning installed apps…", "正在扫描已安装的应用…"))
                        if stage == 1 {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(L("done", "完成")).foregroundStyle(Theme.accent)
                        }
                    }
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.dim)
                    .transition(.opacity)
                }

                if stage >= 2, !apps.isEmpty {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 72), spacing: 10)],
                        alignment: .leading, spacing: 14
                    ) {
                        ForEach(Array(apps.enumerated()), id: \.offset) { index, app in
                            let shown = index < revealed
                            VStack(spacing: 6) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                                    .resizable()
                                    .frame(width: 46, height: 46)
                                    .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                                    .overlay(alignment: .topTrailing) {
                                        if newBundleIDs.contains(app.bundleID) {
                                            Text(L("NEW", "新"))
                                                .font(Theme.mono(8.5, weight: .bold))
                                                .foregroundStyle(.black)
                                                .padding(.horizontal, 4.5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Theme.accent))
                                                .offset(x: 9, y: -5)
                                        }
                                    }
                                Text(app.name)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                            .scaleEffect(shown ? 1 : 0.4)
                            .offset(y: shown ? 0 : 18)
                            .opacity(shown ? 1 : 0)
                        }
                    }
                }

                if stage >= 3 {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L(
                                "Found \(config.terminals.count) terminals and \(config.editors.count) editors.",
                                "检测到 \(config.terminals.count) 个终端、\(config.editors.count) 个编辑器。"))
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(detail)
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.dim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if isIntro {
                            HStack(spacing: 10) {
                                Button(extensionEnabled
                                       ? L("Get Started", "开始使用")
                                       : L("Add to Finder", "添加到 Finder"),
                                       action: primaryAction)
                                    .buttonStyle(PrimaryButtonStyle(large: true))
                                    .keyboardShortcut(.defaultAction)
                                if !extensionEnabled {
                                    Button(L("Later", "稍后"), action: dismiss)
                                        .buttonStyle(GhostButtonStyle())
                                }
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: 10)))
                }
            }
            .frame(width: 560, alignment: .leading)
            // Anchored to the top so the prompt stays put while later stages appear.
            .padding(.top, 104)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        // A rescan needs no decision: a click anywhere closes it early.
        .contentShape(Rectangle())
        .onTapGesture {
            if !isIntro {
                dismiss()
            }
        }
        .task { await play() }
    }

    private var detail: String {
        guard isIntro else {
            let names = apps.filter { newBundleIDs.contains($0.bundleID) }.map(\.name)
            return names.isEmpty
                ? L("No new apps since the last scan.", "与上次扫描相比，没有新的应用。")
                : L("New: \(names.joined(separator: ", ")).", "新发现：\(names.joined(separator: "、"))。")
        }
        return extensionEnabled
            ? L("NewTerm is connected to Finder. Pick your defaults next.",
                "NewTerm 已接入 Finder。接下来选择你的默认应用。")
            : L("Add NewTerm to Finder to open any folder in them from the context menu and toolbar.",
                "把 NewTerm 添加到 Finder，即可从右键菜单和工具栏在它们当中打开任意文件夹。")
    }

    private func play() async {
        let command = isIntro ? "newterm" : "newterm --rescan"
        guard !reduceMotion else {
            typed = command
            revealed = apps.count
            stage = 3
            if !isIntro {
                try? await pause(1.6)
                if !Task.isCancelled { dismiss() }
            }
            return
        }
        // The rescan variant runs at a quicker pace: it is a repeated action.
        let pace = isIntro ? 1.0 : 0.6
        do {
            try await pause(0.45 * pace)
            for character in command {
                typed.append(character)
                try await pause(0.075 * pace)
            }
            try await pause(0.3 * pace)
            withAnimation(.easeOut(duration: 0.25)) { stage = 1 }
            try await pause(0.9 * pace)
            withAnimation(.easeOut(duration: 0.25)) { stage = 2 }
            for index in apps.indices {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) { revealed = index + 1 }
                try await pause(0.09 * pace)
            }
            try await pause(0.35)
            withAnimation(.easeOut(duration: 0.35)) { stage = 3 }
            if !isIntro {
                try await pause(2.0)
                dismiss()
            }
        } catch {
            // Dismissed mid-sequence.
        }
    }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

// MARK: - Live preview

/// Left column: a self-playing scene that shows what the current settings do.
///
///     phase 0  pointer rests on a folder
///     phase 1  context menu opens (built from the current config)
///     phase 2  pointer moves onto the first item, which highlights
///     phase 3  the default terminal opens at that folder
///
/// Any change to the previewed menu restarts the loop at phase 2, so the
/// effect of a setting is visible immediately.
private struct PreviewColumn: View {
    let config: Config
    @State private var phase = 2
    @State private var hasPlayed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Text(L("LIVE PREVIEW", "实时预览"))
                    .font(Theme.mono(10.5, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Theme.dim)
                Spacer()
                // Step indicator for the loop.
                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { step in
                        Capsule()
                            .fill(step == phase ? Theme.accent : Color.white.opacity(0.14))
                            .frame(width: step == phase ? 14 : 5, height: 3)
                    }
                }
            }

            PreviewScene(config: config, phase: phase)

            Spacer(minLength: 0)

            Text(L("Toolbar button: Finder ❯ View ❯ Customize Toolbar…",
                   "工具栏按钮：Finder ❯ 显示 ❯ 自定义工具栏…"))
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .task(id: previewKey) { await play() }
    }

    private func play() async {
        guard !reduceMotion else {
            phase = 2
            return
        }
        var resumeAtMenu = hasPlayed
        hasPlayed = true
        while !Task.isCancelled {
            if resumeAtMenu {
                // A setting changed: hold on the menu so the change can be read.
                resumeAtMenu = false
                guard await show(2, for: 2.6) else { return }
            } else {
                guard await show(0, for: 0.9), await show(1, for: 0.8),
                      await show(2, for: 1.1) else { return }
            }
            guard await show(3, for: 3.4) else { return }
        }
    }

    /// Returns false when the loop was cancelled (the view went away or the config changed).
    private func show(_ next: Int, for seconds: Double) async -> Bool {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { phase = next }
        do {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            return true
        } catch {
            return false
        }
    }

    /// Changes whenever the previewed menu changes; restarts the loop.
    private var previewKey: [String] {
        MenuPreview.items(for: config).map(\.title)
            + [config.groupInSubmenu ? "grouped" : "flat",
               config.defaultApp(.terminal)?.bundleID ?? "-"]
    }
}

/// Mirrors `FinderSync.menu(for:)` for the context menu on a folder.
private enum MenuPreview {
    struct Item: Identifiable {
        var title: String
        var icon: NSImage?
        var symbol: String?
        var hasSubmenu = false
        var id: String { title }
    }

    static func items(for config: Config) -> [Item] {
        var items: [Item] = []
        var hasOthers = false
        for kind in config.menuKinds {
            guard let app = config.defaultApp(kind) else { continue }
            items.append(Item(
                title: L("Open in \(app.name)", "在 \(app.name) 中打开"),
                icon: NSWorkspace.shared.icon(forFile: app.path)))
            hasOthers = hasOthers || config.enabledApps(kind).count > 1
        }
        if config.showOthersSubmenu, hasOthers {
            items.append(Item(
                title: L("Open in Other App", "用其他应用打开"), hasSubmenu: true))
        }
        if items.isEmpty {
            items.append(Item(title: L("Open Terminal Here", "在此处打开终端"), symbol: "terminal"))
        }
        if config.showCopyPath {
            items.append(Item(title: L("Copy Path", "拷贝路径"), symbol: "doc.on.doc"))
        }
        return items
    }
}

/// Finder window, context menu, pointer and terminal window, layered and driven by `phase`.
private struct PreviewScene: View {
    let config: Config
    let phase: Int

    private var menuVisible: Bool { phase == 1 || phase == 2 }
    private var terminalVisible: Bool { phase == 3 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            FinderMock()
                .opacity(terminalVisible ? 0.55 : 1)

            menus
                .scaleEffect(menuVisible ? 1 : 0.92, anchor: .topLeading)
                .opacity(menuVisible ? 1 : 0)
                .offset(x: 58, y: 84)

            TerminalMock(app: config.defaultApp(.terminal))
                .scaleEffect(terminalVisible ? 1 : 0.86, anchor: .bottom)
                .opacity(terminalVisible ? 1 : 0)
                .offset(x: 22, y: terminalVisible ? 196 : 222)

            Image(systemName: "cursorarrow")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                .offset(x: phase >= 2 ? 128 : 60, y: phase >= 2 ? 96 : 68)
                .opacity(terminalVisible ? 0 : 1)
        }
        .frame(height: 384, alignment: .topLeading)
    }

    @ViewBuilder
    private var menus: some View {
        let items = MenuPreview.items(for: config)
        if config.groupInSubmenu {
            // Collapsed form: a single "NewTerm" item whose submenu holds everything.
            VStack(alignment: .leading, spacing: 5) {
                MockMenu(items: [MenuPreview.Item(
                    title: "NewTerm", symbol: "terminal", hasSubmenu: true)],
                         highlightFirst: phase >= 2)
                MockMenu(items: items, highlightFirst: false)
                    .padding(.leading, 26)
            }
        } else {
            MockMenu(items: items, highlightFirst: phase >= 2)
        }
    }
}

private struct FinderMock: View {
    private let files: [(name: String, folder: Bool)] = [
        ("api-server", true), ("newterm", true), ("notes", true),
        ("README.md", false), ("todo.txt", false),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle().fill(Color.white.opacity(0.16)).frame(width: 9, height: 9)
                }
                Text("Projects")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.leading, 6)
                Spacer()
                Text(">_")
                    .font(Theme.mono(9.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2.5)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.1)))
            }
            .padding(.horizontal, 11)
            .frame(height: 32)

            Rectangle().fill(Theme.stroke).frame(height: 1)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(files, id: \.name) { file in
                    HStack(spacing: 7) {
                        Image(systemName: file.folder ? "folder.fill" : "doc.text.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(file.folder
                                ? Color(red: 0.35, green: 0.66, blue: 0.98) : Color.white.opacity(0.4))
                            .frame(width: 15)
                        Text(file.name)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 23)
                    .background(file.name == "newterm" ? Theme.menuSelection.opacity(0.28) : .clear)
                }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .topLeading)

            Spacer(minLength: 0)
        }
        .frame(height: 262)
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.stroke))
    }
}

/// The default terminal, opened at the folder the menu was invoked on.
private struct TerminalMock: View {
    let app: AppEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 8, height: 8)
                Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 8, height: 8)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 8, height: 8)
                Spacer()
                if let app {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 13, height: 13)
                }
                Text(app?.name ?? "Terminal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer()
                Color.clear.frame(width: 36, height: 1)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Color.white.opacity(0.06))

            VStack(alignment: .leading, spacing: 5) {
                Text("~/Projects/newterm")
                    .foregroundStyle(Color(red: 0.45, green: 0.74, blue: 1.0))
                HStack(spacing: 6) {
                    Text("❯").foregroundStyle(Theme.accent)
                    BlinkingCursor(width: 6.5, height: 13)
                }
            }
            .font(Theme.mono(11.5))
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 252, height: 150)
        .background(Color(red: 0.055, green: 0.06, blue: 0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.accent.opacity(0.45)))
        .shadow(color: Theme.accent.opacity(0.22), radius: 22)
        .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
    }
}

private struct MockMenu: View {
    let items: [MenuPreview.Item]
    var highlightFirst = true

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let selected = index == 0 && highlightFirst
                HStack(spacing: 7) {
                    Group {
                        if let icon = item.icon {
                            Image(nsImage: icon).resizable()
                        } else if let symbol = item.symbol {
                            Image(systemName: symbol)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(selected ? 1 : 0.75))
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: 15, height: 15)
                    Text(item.title)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.9))
                        .lineLimit(1)
                    Spacer(minLength: 10)
                    if item.hasSubmenu {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 23)
                .background(RoundedRectangle(cornerRadius: 5)
                    .fill(selected ? Theme.menuSelection : .clear))
            }
        }
        .padding(5)
        .frame(width: 208)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(red: 0.17, green: 0.185, blue: 0.23)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.13)))
        .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
    }
}

// MARK: - App list pane

/// Reorderable list of apps for one kind. The default app is chosen on the row itself.
private struct AppListPane: View {
    @ObservedObject var store: SettingsStore
    let kind: AppKind
    /// Re-detects apps and plays the scan sequence.
    let rescan: () -> Void
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            List {
                ForEach($store.config[dynamicMember: kind.listKeyPath]) { $app in
                    AppRow(
                        app: $app,
                        isDefault: store.config.defaultApp(kind)?.bundleID == app.bundleID,
                        makeDefault: { store.config[keyPath: kind.defaultKeyPath] = app.bundleID },
                        remove: { store.remove(app, kind: kind) })
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
                }
                .onMove { source, destination in
                    store.move(kind: kind, fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            // Cancel the list's built-in horizontal inset so rows align with the pane.
            .padding(.horizontal, -8)
            .overlay {
                if store.config.apps(kind).isEmpty {
                    Text(L("Nothing detected", "未检测到应用"))
                        .foregroundStyle(Theme.dim)
                }
            }

            Text(kind == .terminal
                 ? L("Drag to reorder. A terminal opens at the selected folder, or at the parent folder of a selected file.",
                     "拖动调整菜单顺序。终端在所选文件夹打开；选中文件时在其父文件夹打开。")
                 : L("Drag to reorder. These apps receive every selected item, so any app that opens files or folders can be added.",
                     "拖动调整菜单顺序。这些应用会收到全部选中项，任何能打开文件或文件夹的应用都可以添加。"))
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button(L("Rescan", "重新扫描"), action: rescan)
                    .buttonStyle(GhostButtonStyle())
                Button(L("Add App…", "添加应用…")) { pickCustomApp() }
                    .buttonStyle(GhostButtonStyle())
                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.warning)
                        .lineLimit(2)
                }
                Spacer()
                if kind == .terminal {
                    Button {
                        test()
                    } label: {
                        Label(L("Test", "测试"), systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(store.config.defaultApp(.terminal) == nil)
                }
            }
        }
    }

    private func pickCustomApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            store.addCustomApp(at: url, kind: kind)
        }
    }

    /// Opens the home directory in the default terminal.
    private func test() {
        guard let terminal = store.config.defaultApp(.terminal) else { return }
        Launcher.open(paths: [NSHomeDirectory()], in: terminal, kind: .terminal) { error in
            errorMessage = error?.localizedDescription
        }
    }
}

private struct AppRow: View {
    @Binding var app: AppEntry
    let isDefault: Bool
    let makeDefault: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(hovering ? 0.45 : 0.18))

            Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                .resizable()
                .frame(width: 32, height: 32)
                .saturation(app.enabled ? 1 : 0)
                .opacity(app.enabled ? 1 : 0.45)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(app.enabled ? 1 : 0.45))
                Text(app.bundleID)
                    .font(Theme.mono(10.5))
                    .foregroundStyle(.white.opacity(app.enabled ? 0.42 : 0.25))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isDefault {
                Text(L("DEFAULT", "默认"))
                    .font(Theme.mono(10, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Theme.accent))
            } else if app.enabled, hovering {
                Button(L("Set as default", "设为默认"), action: makeDefault)
                    .buttonStyle(GhostButtonStyle(compact: true))
            }

            if app.isCustom, hovering {
                Button(action: remove) {
                    Image(systemName: "trash")
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                .help(L("Remove", "移除"))
            }

            Toggle("", isOn: $app.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 11)
            .fill(hovering ? Theme.surfaceHover : Theme.surface))
        .background(RoundedRectangle(cornerRadius: 11).fill(LinearGradient(
            colors: [Theme.accent.opacity(isDefault ? 0.16 : 0), .clear],
            startPoint: .leading, endPoint: .trailing)))
        .overlay(RoundedRectangle(cornerRadius: 11)
            .strokeBorder(isDefault ? Theme.accent.opacity(0.55) : Theme.stroke))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

// MARK: - Menu pane

/// Options controlling the shape of the Finder menus.
private struct MenuPane: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(spacing: 8) {
            OptionCard(
                symbol: "chevron.left.forwardslash.chevron.right",
                title: L("Editors and other apps", "编辑器与其他应用"),
                detail: L("Add the default editor to the menu.", "在菜单中加入默认编辑器。"),
                isOn: $store.config.showEditors)
            OptionCard(
                symbol: "list.bullet.indent",
                title: L("“Open in Other App” submenu", "“用其他应用打开”子菜单"),
                detail: L("Offer the remaining enabled apps in a submenu.",
                          "把其余已启用的应用收进一个子菜单。"),
                isOn: $store.config.showOthersSubmenu)
            OptionCard(
                symbol: "doc.on.doc",
                title: L("Copy Path", "拷贝路径"),
                detail: L("Copy the paths of the selected items, one per line.",
                          "拷贝所选项目的路径，每行一个。"),
                isOn: $store.config.showCopyPath)
            OptionCard(
                symbol: "rectangle.compress.vertical",
                title: L("Single “NewTerm” submenu", "收进一个“NewTerm”子菜单"),
                detail: L("Keep the context menu short: one item holds everything.",
                          "保持右键菜单简短：全部菜单项收在一项之内。"),
                isOn: $store.config.groupInSubmenu)
            Spacer(minLength: 0)
        }
    }
}

private struct OptionCard: View {
    let symbol: String
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isOn ? Theme.accent : Theme.dim)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(isOn ? Theme.accent.opacity(0.14) : Color.white.opacity(0.05)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn.animation(.spring(response: 0.3, dampingFraction: 0.85)))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 13)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 11).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.stroke))
    }
}

// MARK: - Shared controls

private struct StatusPill: View {
    let color: Color
    let text: String
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .shadow(color: color.opacity(0.9), radius: 4)
                // Expanding ring: the indicator reads as live.
                .overlay(
                    Circle()
                        .stroke(color, lineWidth: 1)
                        .scaleEffect(pulsing ? 2.6 : 1)
                        .opacity(pulsing ? 0 : 0.8))
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.88))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5.5)
        .background(Capsule().fill(color.opacity(0.13)))
        .overlay(Capsule().strokeBorder(color.opacity(0.32)))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
    }
}

private struct BlinkingCursor: View {
    var width: CGFloat = 8
    var height: CGFloat = 16
    @State private var visible = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(Theme.accent)
            .frame(width: width, height: height)
            .opacity(visible ? 1 : 0.1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    visible = false
                }
            }
    }
}

/// Window background: slate gradient, a green glow behind the wordmark, and a dot grid.
private struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(
                colors: [Theme.accent.opacity(0.13), .clear],
                center: UnitPoint(x: 0.14, y: 0), startRadius: 0, endRadius: 430)
            RadialGradient(
                colors: [Theme.menuSelection.opacity(0.10), .clear],
                center: UnitPoint(x: 1, y: 1), startRadius: 0, endRadius: 460)
            Canvas { context, size in
                let spacing: CGFloat = 22
                var y: CGFloat = spacing / 2
                while y < size.height {
                    var x: CGFloat = spacing / 2
                    while x < size.width {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)),
                            with: .color(.white.opacity(0.055)))
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
    }
}

private struct GhostButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .medium))
            .foregroundStyle(.white.opacity(isEnabled ? 0.88 : 0.35))
            .padding(.horizontal, compact ? 8 : 11)
            .padding(.vertical, compact ? 3.5 : 5.5)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.07)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.13)))
            .contentShape(Capsule())
    }
}

private struct PrimaryButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 14 : 12, weight: .semibold))
            .foregroundStyle(.black.opacity(isEnabled ? 0.92 : 0.5))
            .padding(.horizontal, large ? 20 : 13)
            .padding(.vertical, large ? 9 : 5.5)
            .background(Capsule().fill(Theme.accent.opacity(
                !isEnabled ? 0.35 : configuration.isPressed ? 0.75 : 1)))
            .contentShape(Capsule())
    }
}
