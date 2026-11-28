<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="NewTerm 图标">
</p>

<h1 align="center">NewTerm</h1>

<p align="center">
  在你选定的终端或编辑器中打开当前 Finder 文件夹。<br>
  TermHere 的持续维护替代品。
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="https://cch123.github.io/newterm/">项目主页</a> ·
  <a href="https://github.com/cch123/newterm/releases/latest">下载</a>
</p>

<p align="center">
  <img src="docs/screenshot-zh.png" width="760" alt="NewTerm 设置窗口，左侧为 Finder 右键菜单的实时预览">
</p>

## 功能

- **Finder 右键菜单与工具栏按钮**：可作用于文件夹、文件（打开其父文件夹）或窗口空白处。
- **自动检测**：通过 LaunchServices 按 bundle identifier 查找已安装的终端和编辑器，包括安装在 `/Applications` 之外的应用（JetBrains Toolbox、Homebrew、Nix）。
- **自选默认应用**：分别选择默认终端和默认编辑器，其余已启用的应用收在“用其他应用打开”子菜单中。
- **编辑器与其他应用**：编辑器会收到全部选中项，支持多选。任何能打开文件或文件夹的应用都可以手动添加（例如 Git 客户端）。
- **拷贝路径**：拷贝所选项目的 POSIX 路径，每行一个。
- **菜单可配置**：拖动排序、隐藏单个应用，或把全部菜单项收进一个子菜单。
- **无常驻进程，无需“自动化”权限**：应用按需启动，拉起目标应用后即退出。

## 支持的应用

**终端：** Terminal、iTerm2、Ghostty、Warp、cmux、kitty、WezTerm、Alacritty、Rio、Hyper、Tabby。

**编辑器：** Visual Studio Code（含 Insiders）、VSCodium、Cursor、Windsurf、Zed、Xcode、Sublime Text、Nova、BBEdit、TextMate、CotEditor、MacVim、Neovide、Emacs、JetBrains 系列 IDE、Android Studio、TextEdit。

其他应用可以在设置窗口中通过 **添加应用…** 加入。

> Terminal、iTerm2、Ghostty、Warp、cmux 已在维护者的机器上验证。kitty、WezTerm、Alacritty、Rio、Hyper、Tabby 的启动命令依据各项目文档中的命令行接口编写，尚未在该机器上验证；如有问题请提交 issue。

## 安装

需要 macOS 13 或更高版本。

1. 从 [Releases](https://github.com/cch123/newterm/releases/latest) 下载 `NewTerm-x.y.z.dmg`，打开后把 NewTerm 拖到“应用程序”文件夹。同时提供应用的 `.zip` 压缩包。
2. 打开 NewTerm，点击 **添加到 Finder**。它会启用 Finder 扩展并重新启动 Finder，使菜单项立即出现。
3. 选择默认终端和默认编辑器。
4. 可选：在 Finder 中选择 **显示 > 自定义工具栏…**，把 NewTerm 按钮拖进工具栏。

## 工作原理

```
Finder 右键菜单 / 工具栏按钮
      │
      ▼
NewTermFinder.appex   Finder Sync 扩展（沙盒内）
      │  读取   ~/Library/Application Support/NewTerm/config.json
      │  打开   newterm://open?path=<路径>&kind=<terminal|editor>&app=<bundle id>
      ▼
NewTerm.app           宿主应用（非沙盒）
      ├─ 由 URL 启动 ──> 启动目标应用 ──> 退出
      └─ 由用户启动 ──> 扫描已安装应用 ──> 显示设置窗口
```

Finder Sync 扩展必须运行在沙盒内，无法带参数启动其他应用，因此扩展通过自定义 URL scheme 把请求转交给宿主应用。路径只会以文档 URL 或 `argv` 元素的形式传给目标应用，不经过 shell 或 AppleScript，所以构造的文件名无法注入命令。

## 从源码构建

需要 Xcode 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）。

```sh
make build     # ad-hoc 签名构建，产物在 build/Release
make install   # 复制到 /Applications 并启用 Finder 扩展
make uninstall
```

发布版本使用 Developer ID 证书签名并经过公证（notarization）：

```sh
make dist TEAM_ID=XXXXXXXXXX   # 生成 build/NewTerm-x.y.z.zip 和 .dmg
```

公证使用 Xcode 中已登录的开发者账号（Settings > Accounts）。磁盘映像由 [dmgbuild](https://github.com/dmgbuild/dmgbuild) 生成，`make` 会把它安装到 `build/` 下的虚拟环境中。

要把某个终端或编辑器加入内置目录，修改 [`App/Launcher.swift`](App/Launcher.swift) 中的 `AppCatalog`。

## 致谢

NewTerm 受 [TermHere](https://github.com/hbang/TermHere) 和 [OpenInTerminal](https://github.com/Ji4n1ng/OpenInTerminal) 启发。

## 许可证

[MIT](LICENSE)
