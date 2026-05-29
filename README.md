# JSON Vault

A native macOS menu bar app for cleaning, storing, viewing, and comparing JSON payloads. Built for developers who paste raw logs (Android logcat, iOS Console, Docker) and want pretty, browsable JSON in one step.

## Features

- **JSON Cleaner** — strips Android logcat prefixes (including OkHttp split-key chunks), iOS Console timestamps, Docker/journalctl prefixes, log levels. Repairs smart quotes and trailing commas.
- **Menu bar** — lives in the status bar. Left-click opens the popover; right-click shows the context menu.
- **Global hotkeys** — ⌘⇧J opens the popover and ⌃⌘⇧J opens the vault from any app.
- **JSON tree** — collapsible nodes, type-color-coded, click-to-copy JSONPath, clickable URLs, inline search.
- **Vault window** — sidebar with search, star, rename, duplicate, delete. Keyboard-driven.
- **Compare mode** — two entries side by side, structural diff with added/removed/changed highlights and counts.
- **Theme switch** — System / Light / Dark, persisted across launches.
- **Import / Export** — single `.json` vault file, merges by UUID.

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon or Intel

## Build

Open `JSONVault.xcodeproj` in Xcode 15+, select the `JSONVault` scheme, and press ⌘R.

No third-party dependencies.

## Keyboard shortcuts

| Shortcut | Action |
|----------|--------|
| ⌘⇧J | Open popover (global) |
| ⌃⌘⇧J | Open vault window (global) |
| ⌘↩ | Save current entry |
| ⌘K | Clear popover |
| ⌘⇧L | Toggle sidebar (vault window) |
| ⌘D | Toggle compare mode |
| ⌥E | Expand all (tree) |
| ⌥C | Collapse all (tree) |
| ⌘F | Toggle inline search (pane) |

## License

MIT — see [LICENSE](LICENSE).
