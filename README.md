<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="NewTerm icon">
</p>

<h1 align="center">NewTerm</h1>

<p align="center">
  Open the current Finder folder in the terminal or editor of your choice.<br>
  A maintained replacement for TermHere.
</p>

<p align="center">
  <a href="README.zh-CN.md">中文</a> ·
  <a href="https://cch123.github.io/newterm/">Website</a> ·
  <a href="https://github.com/cch123/newterm/releases/latest">Download</a>
</p>

<p align="center">
  <img src="docs/screenshot-en.png" width="760" alt="NewTerm settings window with a live preview of the Finder context menu">
</p>

## Features

- **Finder context menu and toolbar button** — on a folder, on a file (opens its parent folder), or on the window background.
- **Automatic detection** — installed terminals and editors are found through LaunchServices by bundle identifier, including apps outside `/Applications` (JetBrains Toolbox, Homebrew, Nix).
- **Choose your default** — pick a default terminal and a default editor; the remaining enabled apps are available in an "Open in Other App" submenu.
- **Editors and other apps** — editors receive every selected item, so multi-selection works. Any app that opens files or folders can be added manually (for example a Git client).
- **Copy Path** — copies the POSIX paths of the selection, one per line.
- **Configurable menu** — drag to reorder, hide individual apps, or collapse everything into a single submenu.
- **No background process, no Automation permission** — the app starts on demand, launches the target, and exits.

## Supported apps

**Terminals:** Terminal, iTerm2, Ghostty, Warp, cmux, kitty, WezTerm, Alacritty, Rio, Hyper, Tabby.

**Editors:** Visual Studio Code (and Insiders), VSCodium, Cursor, Windsurf, Zed, Xcode, Sublime Text, Nova, BBEdit, TextMate, CotEditor, MacVim, Neovide, Emacs, the JetBrains IDEs, Android Studio, TextEdit.

Anything else can be added with **Add App…** in the settings window.

> Terminal, iTerm2, Ghostty, Warp and cmux are verified on the maintainer's machine. The launch commands for kitty, WezTerm, Alacritty, Rio, Hyper and Tabby follow each project's documented CLI but have not been verified there; please open an issue if one misbehaves.

## Install

Requires macOS 13 or later.

1. Download `NewTerm-x.y.z.dmg` from [Releases](https://github.com/cch123/newterm/releases/latest), open it, and drag NewTerm onto the Applications folder. A `.zip` of the app is also provided.
2. Open NewTerm and click **Add to Finder**. This enables the Finder extension and restarts Finder so the menu items appear.
3. Choose your default terminal and editor.
4. Optional: in Finder, choose **View > Customize Toolbar…** and drag the NewTerm button into the toolbar.

## How it works

```
Finder context menu / toolbar button
      │
      ▼
NewTermFinder.appex   Finder Sync extension (sandboxed)
      │  reads   ~/Library/Application Support/NewTerm/config.json
      │  opens   newterm://open?path=<path>&kind=<terminal|editor>&app=<bundle id>
      ▼
NewTerm.app           host app (not sandboxed)
      ├─ launched by URL ──> launch the target app ──> exit
      └─ launched by user ─> scan installed apps ──> show settings
```

Finder Sync extensions must be sandboxed and cannot start other applications with arguments, so the extension forwards each request to the host app through a custom URL scheme. Paths reach the target application only as document URLs or `argv` elements; they never pass through a shell or AppleScript, so a crafted file name cannot inject commands.

## Build from source

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
make build     # ad-hoc signed build in build/Release
make install   # copy to /Applications and enable the Finder extension
make uninstall
```

Release builds are signed with a Developer ID certificate and notarized:

```sh
make dist TEAM_ID=XXXXXXXXXX   # build/NewTerm-x.y.z.zip and .dmg
```

Notarization uses the developer account signed in to Xcode (Settings > Accounts). The disk image is built with [dmgbuild](https://github.com/dmgbuild/dmgbuild), which `make` installs into a virtual environment under `build/`.

To add a terminal or editor to the built-in catalog, edit `AppCatalog` in [`App/Launcher.swift`](App/Launcher.swift).

## Acknowledgements

NewTerm is inspired by [TermHere](https://github.com/hbang/TermHere) and [OpenInTerminal](https://github.com/Ji4n1ng/OpenInTerminal).

## License

[MIT](LICENSE)
