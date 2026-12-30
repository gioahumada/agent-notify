<p align="center">
  <img src=".github/assets/icon.png" width="128" height="128" alt="Agent Notify icon">
</p>

<h1 align="center">Agent Notify</h1>

<p align="center">
  A macOS menu bar app that shows a notification on screen when a coding agent finishes or needs your permission.
</p>

<p align="center">
  <a href="https://github.com/gioahumada/agent-notify/releases/latest"><img src="https://img.shields.io/github/v/release/gioahumada/agent-notify?style=flat-square&color=1d1d1f" alt="Latest release"></a>
  <a href="https://github.com/gioahumada/agent-notify/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/gioahumada/agent-notify/ci.yml?branch=main&style=flat-square&label=CI" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/SwiftUI-0A84FF?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Xcode-26-147EFB?style=flat-square&logo=xcode&logoColor=white" alt="Xcode 26">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/gioahumada/agent-notify?style=flat-square&color=8e8e93" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/gioahumada/agent-notify/releases/latest"><b>Download</b></a> ·
  <a href="#install">Install</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#build">Build</a>
</p>

---

## Supported agents

| | Agent | Finished | Needs permission |
|:-:|---|:-:|:-:|
| <img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-svg/icons/claudecode-color.svg" width="24" height="24"> | Claude Code | ✓ | ✓ |
| <img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-svg/icons/codex-color.svg" width="24" height="24"> | Codex | ✓ | ✓ |
| <img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-svg/icons/geminicli-color.svg" width="24" height="24"> | Gemini CLI | ✓ | ✓ |
| <img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-svg/icons/antigravity-color.svg" width="24" height="24"> | Antigravity | ✓ | |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/dark/cursor.png"><img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/light/cursor.png" width="24" height="24"></picture> | Cursor | ✓ | |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/dark/opencode.png"><img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/light/opencode.png" width="24" height="24"></picture> | OpenCode | ✓ | ✓ |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/dark/pi.png"><img src="https://raw.githubusercontent.com/lobehub/lobe-icons/refs/heads/master/packages/static-png/light/pi.png" width="24" height="24"></picture> | Pi | ✓ | |
| <picture><source media="(prefers-color-scheme: dark)" srcset=".github/assets/droid-dark.svg"><img src=".github/assets/droid-light.svg" width="24" height="24"></picture> | Factory Droid | ✓ | ✓ |

## Features

- **Notifications that match your Mac**: Liquid Glass, island, banner, terminal and cinematic styles, each with its own font, picture, background and sound.
- **Make them yours**: edit any style, duplicate it, or restore an included style to its original design.
- **Stays out of the way**: pause from the menu bar, close notices automatically, and keep quiet while chosen apps are in front.
- **Careful with your setup**: installing an agent only adds Agent Notify's hook, backs the file up first, and uninstalling removes only what it added.
- **Updates itself** from GitHub releases, checking each download's size, SHA-256 and Ed25519 signature.

## Install

1. Download `Agent-Notify-<version>.dmg` from [Releases](https://github.com/gioahumada/agent-notify/releases/latest) and drag Agent Notify to Applications.
2. Open it. The app is signed locally, not notarized, so the first time macOS blocks it: open **System Settings › Privacy & Security** and click **Open Anyway**, or run:

   ```sh
   xattr -dr com.apple.quarantine "/Applications/Agent Notify.app"
   ```

3. In **Settings › Agents**, install the agents you use. Codex also asks you to trust the new hook: run `/hooks` inside it.

Agent Notify checks for updates once a day; you can turn that off or check now in **Settings › General**.

## How it works

Installing an agent adds a hook to its own configuration. The hook runs the `agent-notify` command bundled in the app, which passes the event to the app over a local socket and opens the app if it is closed. You don't need to keep the app open or start it at login.

Each configuration file is backed up before a change, in `~/Library/Application Support/Agent Notify/Backups`. To use your own icon for an agent, put a PNG in the `Icons` folder next to it, named after the agent, such as `claude.png`.

You can also send your own notifications:

```sh
"$HOME/Library/Application Support/Agent Notify/bin/agent-notify" --message "Build finished"
```

## Build

Requires Xcode 26.

```sh
scripts/build.sh
swift test --package-path Packages/AgentNotifyKit
```

| Folder | What's inside |
|---|---|
| `App/` | The SwiftUI app, its Xcode project, icon and brand art |
| `CLI/` | The `agent-notify` command |
| `Packages/AgentNotifyKit/` | Agent integrations, configuration editing, messaging and release verification, with tests |
| `scripts/` | Build, release, update signing and icon generation |

## Release

Releases are made on a Mac with the GitHub CLI signed in.

```sh
scripts/release.sh key            # once: creates ~/.config/agent-notify/update-signing.key
scripts/release.sh prep 0.2.0     # sets the version; CHANGELOG.md needs a "## 0.2.0" section
scripts/release.sh publish        # builds, signs latest.json and creates the release v0.2.0
```

`key` prints the public half, which goes in `Updater.publicKey`. Keep the private key backed up and out of the repository: without it, published copies can't update.

## License

[MIT](LICENSE). Agent names and logos belong to their owners and only identify each product. Logos come from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT), except Factory's, which comes from its website.
