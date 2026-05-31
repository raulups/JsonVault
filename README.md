<p align="center">
  <img src="docs/screenshots/logo.png" width="128" alt="JSON Vault icon"/>
</p>

<h1 align="center">JSON Vault</h1>

<p align="center">
  A native macOS menu bar app for cleaning, storing, viewing, and comparing JSON payloads.<br/>
  Built for developers who paste raw logs and want pretty, browsable JSON in one step.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-blue?logo=apple" alt="macOS 14+"/>
  <img src="https://img.shields.io/badge/Swift-5.9-orange?logo=swift" alt="Swift 5.9"/>
  <img src="https://img.shields.io/badge/Xcode-15%2B-blue?logo=xcode" alt="Xcode 15+"/>
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"/>
</p>

---

## Overview

JSON Vault lives in your macOS menu bar. Paste any raw log — Android logcat with OkHttp split-key chunks, iOS Console output, Docker timestamps — and it instantly extracts, cleans, and pretty-prints the JSON. Entries are saved to a local vault you can search, star, compare, import and export.

<p align="center">
  <img src="docs/screenshots/menubar-icon.png" width="600" alt="JSON Vault in the menu bar"/>
</p>

---

## Features

### JSON Cleaner

The core engine strips all common log noise before attempting to parse. Applied in order:

| Transform | What it removes |
|-----------|----------------|
| **Android logcat** | `2026-05-26 10:22:56.521 4020-4073 okhttp.OkHttpClient com.example I` prefixes, including OkHttp split-key chunks spread across multiple lines |
| **iOS Console / syslog** | `2026-05-26 10:22:56.521 App[1234:5678]` timestamps |
| **Docker / journalctl** | ISO 8601 timestamps at line start |
| **Log levels** | `DEBUG:`, `[INFO]`, `WARN:`, `[E]`, etc. |
| **JSON extraction** | Finds the outermost `{…}` or `[…]` when there is surrounding noise |
| **Smart quotes** | Converts `"` / `"` / `'` / `'` to straight ASCII equivalents |
| **Trailing commas** | Removes `,}` and `,]` before parsing |

The result carries a `transforms` array so the UI shows exactly which steps were applied as badges.

**Handles the hard case** — OkHttp log chunking splits JSON keys across lines:

```
   {"user":{"na
2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient  com.example  I  me":"Alice"}}
```

JSON Vault reassembles the fragments before parsing. The output is always `{"user":{"name":"Alice"}}`.

---

### Menu Bar Integration

- Lives in the status bar (no Dock icon by default)
- **Left-click** — toggles the popover
- **Right-click** — context menu with quick actions:
  - Open Vault Window
  - Paste & Save from Clipboard
  - Settings
  - Quit

---

### Popover

A compact ~460×600 floating window anchored to the menu bar icon.

- **Title field** — auto-generated from JSON content, editable
- **JSON textarea** — paste anything; live cleaning fires after a 180 ms debounce
- **Status pill** — `waiting` / `valid` / `cleaned & parsed` / `invalid + error message`
- **Transform badges** — one badge per transform applied (e.g. `stripped_logcat`, `fixed_smart_quotes`)
- **Inline tree preview** — collapsible depth-1 preview appears as soon as JSON is valid
- **Bottom bar actions**: Clear · Open Vault · Copy Clean · Save

---

### Vault Window

A full resizable window (1400×900 default) with native macOS titlebar.

**Sidebar (~280 px)**
- Search field (filters by title and content)
- Entry list sorted: starred first, then by recency
- Star, rename (inline double-click), duplicate, delete
- Import vault / Export vault buttons

**Content pane(s)**
- Title, metadata (size in KB, creation date)
- Raw / Tree toggle
- Inline search within JSON
- Copy, delete controls
- Up to two panes in compare mode

**Titlebar accessories**
- Theme switcher (System / Light / Dark)
- Compare mode toggle
- Expand all / Collapse all

---

### JSON Tree View

- Collapsible nodes with macOS-native disclosure carets
- **Color-coded by type**: keys, strings, numbers, booleans, nulls, brackets each have distinct palette colors
- **Hover to copy path** — reveals a copy button that writes the full JSONPath (`$.user.address[0].city`) to the clipboard
- **Clickable URLs** — `http`/`https` string values open in the default browser
- **Inline search** — highlights matches, auto-expands ancestor nodes
- **Diff tints** — in compare mode, rows are tinted green (added), red (removed), or amber (changed)
- **5 MB guard** — files over 5 MB show a warning before rendering to protect performance

---

### Compare / Diff Mode

Toggle with **⌘D** or the toolbar button to open a second pane.

- Structural diff by JSON path — every key is compared recursively
- Visual tinting per row: added (green), removed (red), changed (amber)
- **Diff bar** at the bottom: `+12 added · −3 removed · ~5 changed` with a "Clear diff" button
- Drag an entry from the sidebar to either pane to assign it

---

### Theme Switch

Three modes: **System** (follows macOS appearance), **Light**, **Dark**.  
Persisted in `UserDefaults`. Applied via `NSApp.appearance` so it propagates to every window and popover immediately.

---

### Storage

- Local JSON file at `~/Library/Application Support/JSON Vault/vault.json`
- Atomic writes via temp file + `FileManager.replaceItem` — no corruption on crash
- Schema versioning for forward-compatible migrations
- **Export** — NSSavePanel → single `.json` file with the full entry array
- **Import** — NSOpenPanel → merges by UUID, no duplicates

---

### Global Hotkeys

Open JSON Vault from any app without switching focus:

| Shortcut | Action |
|----------|--------|
| **⌘⇧J** | Open / focus the popover |
| **⌃⌘⇧J** | Open the Vault window |

Implemented with Carbon's `RegisterEventHotKey`. Both shortcuts are configurable in Settings.

---

## All Keyboard Shortcuts

| Shortcut | Context | Action |
|----------|---------|--------|
| ⌘⇧J | Global | Open popover |
| ⌃⌘⇧J | Global | Open vault window |
| ⌘↩ | Popover | Save current entry |
| ⌘K | Popover | Clear input |
| ⌘⇧O | Popover | Open vault window |
| Esc | Popover | Close popover |
| ⌘D | Vault | Toggle compare mode |
| ⌘⇧L | Vault | Toggle sidebar |
| ⌘F | Vault pane | Toggle inline search |
| ⌥E | Vault pane | Expand all tree nodes |
| ⌥C | Vault pane | Collapse all tree nodes |

---

## Installation

### Option A — Download the DMG

1. Go to the [**Releases**](../../releases) page and download `JSONVault-x.y.z.dmg`.
2. Open the DMG, drag **JSONVault.app** to your Applications folder.
3. Launch it. The `{}` icon appears in your menu bar.

> **Gatekeeper note:** Because the app is not notarized yet, macOS may block it on first launch.  
> Go to **System Settings → Privacy & Security → Open Anyway** to allow it.

### Option B — Build from source

**Requirements**

- macOS 14 (Sonoma) or later
- Xcode 15 or later
- Apple Silicon or Intel

**Steps**

```bash
git clone https://github.com/arribasc/JsonVault.git
cd JsonVault
open JSONVault.xcodeproj
```

In Xcode:
1. Select the `JSONVault` scheme and your Mac as the destination.
2. Press **⌘R** to build and run.

No Swift Package Manager dependencies are needed. The project has zero third-party libraries.

**Running tests**

```bash
xcodebuild test \
  -scheme JSONVault \
  -destination 'platform=macOS'
```

Or press **⌘U** inside Xcode. The test suite covers:

| Test file | Cases | What it covers |
|-----------|-------|----------------|
| `JSONCleanerTests.swift` | 13 | Logcat (including OkHttp split-key), iOS Console, Docker, log levels, soft repair |
| `JSONDifferTests.swift` | — | Structural diff, added/removed/changed detection |
| `VaultStorageTests.swift` | 12 | CRUD, atomic writes, import/export, dedup |

---

## Architecture

```
JSONVault/
├── App/
│   ├── JSONVaultApp.swift       # SwiftUI App entry point
│   ├── AppDelegate.swift        # NSApplicationDelegate
│   └── MenuBarController.swift  # NSStatusItem + NSPopover lifecycle
├── Models/
│   ├── Entry.swift              # Vault entry (UUID, title, JSON, timestamps, starred)
│   ├── CleanResult.swift        # Cleaner output with transforms array
│   ├── DiffResult.swift         # Structural diff output
│   ├── JSONNode.swift           # Tree node for JSONTreeView
│   └── JSONValue.swift          # Codable/Equatable JSON value wrapper
├── Services/
│   ├── JSONCleaner.swift        # Log stripping + soft repair engine
│   ├── JSONDiffer.swift         # Recursive path-based differ
│   ├── VaultStorage.swift       # Actor-based atomic persistence
│   └── HotKeyService.swift      # Carbon global hotkey registration
├── ViewModels/
│   ├── PopoverViewModel.swift   # @Observable popover state + debounced cleaning
│   ├── VaultViewModel.swift     # Vault CRUD, search, compare, diff
│   └── NewEntryPanelViewModel.swift
└── Views/
    ├── PopoverView.swift        # Compact popover surface
    ├── VaultWindow.swift        # Full vault window with NavigationSplitView
    ├── PaneView.swift           # Single content pane (tree/raw + controls)
    ├── JSONTreeView.swift       # Collapsible tree with diff tints + search
    ├── EntryRowView.swift       # Sidebar row with star/rename/duplicate/delete
    ├── DiffBar.swift            # Floating diff summary bar
    ├── NewEntryPanel.swift      # New-entry sheet
    └── ThemeSwitch.swift        # System/Light/Dark picker
```

**Patterns used**

- **MVVM** with `@Observable` (Swift 5.9 macro) — no Combine
- **Actor** for `VaultStorage` — safe concurrent reads/writes
- **Swift Concurrency** (`async`/`await`, `@MainActor`) throughout — no GCD
- **Immutable models** — all state changes return new copies

---

## Requirements

| Component | Minimum |
|-----------|---------|
| macOS | 14.0 (Sonoma) |
| Xcode | 15.0 |
| Swift | 5.9 |
| Architecture | Apple Silicon / Intel |

---

## License

MIT — see [LICENSE](LICENSE).
