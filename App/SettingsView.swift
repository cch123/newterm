import FinderSync
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var extensionEnabled = FIFinderSyncController.isExtensionEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            extensionStatus

            TabView {
                AppListTab(store: store, kind: .terminal)
                    .tabItem { Text(L("Terminals", "终端")) }
                AppListTab(store: store, kind: .editor)
                    .tabItem { Text(L("Editors & Other Apps", "编辑器与其他应用")) }
                MenuTab(store: store)
                    .tabItem { Text(L("Menu", "菜单")) }
            }
        }
        .padding(20)
        .frame(width: 520, height: 580)
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in
            extensionEnabled = FIFinderSyncController.isExtensionEnabled
        }
    }

    private var extensionStatus: some View {
        HStack(spacing: 8) {
            Image(systemName: extensionEnabled
                  ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(extensionEnabled ? .green : .orange)
            Text(extensionEnabled
                 ? L("Finder extension is enabled", "Finder 扩展已启用")
                 : L("Finder extension is not enabled", "Finder 扩展未启用"))
            Spacer()
            Button(L("Extension Settings…", "扩展设置…")) {
                FIFinderSyncController.showExtensionManagementInterface()
            }
        }
    }
}

/// Default picker plus a reorderable list of apps for one kind.
private struct AppListTab: View {
    @ObservedObject var store: SettingsStore
    let kind: AppKind
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(kind == .terminal
                   ? L("Default terminal", "默认终端")
                   : L("Default editor", "默认编辑器"),
                   selection: defaultSelection) {
                ForEach(store.config.enabledApps(kind)) { app in
                    Text(app.name).tag(app.bundleID)
                }
            }
            .disabled(store.config.enabledApps(kind).isEmpty)

            List {
                ForEach($store.config[dynamicMember: kind.listKeyPath]) { $app in
                    row($app)
                }
                .onMove { source, destination in
                    store.move(kind: kind, fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.bordered)
            .overlay {
                if store.config.apps(kind).isEmpty {
                    Text(L("Nothing detected", "未检测到应用"))
                        .foregroundStyle(.secondary)
                }
            }

            Text(kind == .terminal
                 ? L("Drag to reorder. A terminal opens at the selected folder, or at the parent folder of a selected file.",
                     "拖动可调整菜单顺序。终端在所选文件夹打开；选中文件时在其父文件夹打开。")
                 : L("Drag to reorder. These apps receive all selected items, so any app that opens files or folders can be added (e.g. a Git client).",
                     "拖动可调整菜单顺序。这些应用会收到全部选中项，因此可以添加任何能打开文件或文件夹的应用（例如 Git 客户端）。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(L("Rescan", "重新扫描")) { store.rescan() }
                Button(L("Add App…", "添加应用…")) { pickCustomApp() }
                Spacer()
                if kind == .terminal {
                    Button(L("Test", "测试")) { test() }
                        .disabled(store.config.defaultApp(.terminal) == nil)
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(12)
    }

    private func row(_ app: Binding<AppEntry>) -> some View {
        let entry = app.wrappedValue
        return HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path))
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                Text(entry.bundleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if entry.isCustom {
                Button {
                    store.remove(entry, kind: kind)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help(L("Remove", "移除"))
            }
            Toggle("", isOn: app.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.vertical, 2)
    }

    private var defaultSelection: Binding<String> {
        Binding(
            get: { store.config.defaultApp(kind)?.bundleID ?? "" },
            set: { store.config[keyPath: kind.defaultKeyPath] = $0 })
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

/// Options controlling the shape of the Finder menus.
private struct MenuTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(L("Show editors and other apps", "显示编辑器与其他应用"),
                   isOn: $store.config.showEditors)
            Toggle(L("Show non-default apps in an “Open in Other App” submenu",
                     "在“用其他应用打开”子菜单中显示非默认应用"),
                   isOn: $store.config.showOthersSubmenu)
            Toggle(L("Show “Copy Path”", "显示“拷贝路径”"),
                   isOn: $store.config.showCopyPath)
            Toggle(L("Group all items in a single “NewTerm” submenu",
                     "将全部菜单项收进一个“NewTerm”子菜单"),
                   isOn: $store.config.groupInSubmenu)

            Text(L("The Finder toolbar button always lists every enabled app. Add it via View > Customize Toolbar… in Finder.",
                   "Finder 工具栏按钮始终列出全部已启用的应用。可在 Finder 的“显示 > 自定义工具栏…”中添加该按钮。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}
