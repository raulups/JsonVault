# JSON Vault — macOS native app

## What this is
A native macOS menu bar app (status bar item) + main window for cleaning, storing, viewing and comparing JSON payloads. Port of an existing Chrome extension. Aimed at developers who paste raw logs (Android logcat, iOS Console, Docker) and want pretty JSON in one step.

## Target
- macOS 14+ (Sonoma and up)
- Apple Silicon + Intel
- SwiftUI as the primary UI framework, AppKit where SwiftUI falls short (NSVisualEffectView, NSOutlineView for the JSON tree if SwiftUI's DisclosureGroup performance is insufficient)
- Swift 5.9+, Xcode 15+
- No third-party dependencies unless strictly necessary. If a dependency is needed, justify it and use Swift Package Manager.

## Architecture
- **Pattern**: MVVM with `@Observable` (Swift 5.9 macro) for view models. No Combine unless needed for a specific stream.
- **Layers**:
  - `Models/` — plain Swift structs (`Entry`, `CleanResult`, `DiffResult`, `JSONNode`)
  - `Services/` — `JSONCleaner`, `VaultStorage`, `JSONDiffer`, `HotKeyService`
  - `ViewModels/` — `PopoverViewModel`, `VaultViewModel`
  - `Views/` — SwiftUI views split by feature (`PopoverView`, `VaultWindow`, `JSONTreeView`, `EntryListView`, `DiffBar`, `ThemeSwitch`)
  - `App/` — `JSONVaultApp`, `AppDelegate`, `MenuBarController`
- **Persistence**: JSON file at `~/Library/Application Support/JSON Vault/vault.json`. Atomic writes. Migrations handled with a `schemaVersion` field.
- **Concurrency**: Swift Concurrency (`async`/`await`, `@MainActor` on view models). No GCD.

## Surfaces

### 1. Menu bar item (NSStatusItem)
- Custom template SF Symbol icon (use `curlybraces` or `doc.text.magnifyingglass`)
- Left-click → toggles the popover
- Right-click → context menu (Open Vault Window, Paste & Save from Clipboard, Settings, Quit)
- Stays running in background; no Dock icon by default (LSUIElement = true), but a setting lets the user enable Dock presence

### 2. Popover (small window, ~460×600)
- Title field (`TextField`, `.roundedBorder` style but with our own styling)
- Large JSON textarea (`TextEditor` with monospace font)
- Live cleaning as the user types (debounced 180ms)
- Live status pill (waiting / valid / cleaned & parsed / invalid + error message)
- Inline preview tree below the textarea once parsed (depth 1 by default)
- Bottom bar: Clear · Open vault · Copy clean · Save
- Keyboard: ⌘↩ saves, ⌘⇧O opens vault window, ⎋ closes popover

### 3. Main vault window (large, resizable, 1400×900 default)
- `NSWindow` with `.titlebarAppearsTransparent` and `.fullSizeContentView` for the native macOS look
- `NSSplitViewController` (or `HSplitView` in SwiftUI) with:
  - **Sidebar** (~280px): search field, entry list (starred first, then by recency), import/export buttons
  - **Main area**: one or two panes (compare mode toggles the second)
- Title bar tools: theme switch, compare toggle, expand all, collapse all, maximize/restore
- Each pane: title, metadata (size, date), inline search, copy, raw/tree toggle, delete

## Core features (all from the existing Chrome extension)

### JSON cleaner
Strips noise around JSON payloads. Must handle these in order:
1. **Android logcat prefixes**, including ones that split JSON keys mid-string due to okhttp chunking. Example raw input:
```
   {"a":"foo","b":{"cod
   2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient     com.example.app  I  e":"BAR"}}
```
   must become `{"a":"foo","b":{"code":"BAR"}}`. The PID-TID is one token joined by a hyphen, not two.
2. iOS Console / syslog timestamps at line starts
3. Docker / journalctl ISO timestamps
4. Leading log levels (`DEBUG:`, `[INFO]`, etc.)
5. Extracts the substring between the first `{` or `[` and the matching last `}` or `]` if there's noise around
6. Soft repair: smart quotes → straight quotes, trailing commas removed

Return a `CleanResult { ok, cleaned, value, transforms: [String], error? }` so the UI can show which transformations were applied as badges.

### JSON tree view
- Collapsible nodes with disclosure carets matching macOS native style
- Color coding by type (key, string, number, boolean, null, bracket)
- Click any row reveals a tiny "copy path" button → copies JSONPath (`$.foo.bar[0]`) to clipboard
- HTTP/HTTPS string values become clickable (open in default browser)
- Search within current JSON: highlights matches, auto-expands ancestors
- Expand all / Collapse all
- Raw text toggle (shows formatted JSON string with monospace, syntax-highlighted)

### Diff / Compare
- Open two entries side by side
- Structural diff by path: added (green tint), removed (red tint), changed (amber tint)
- Floating diff bar at bottom showing counts

### Storage
- Local JSON file, atomic writes via temp file + `FileManager.replaceItem`
- Each entry: `id` (UUID), `title`, `cleaned` (formatted JSON string), `value` (parsed JSON as `Any`/Codable wrapper), `size`, `createdAt`, `updatedAt`, `starred`, `tags`
- Star, rename, delete, duplicate
- Export vault (NSSavePanel) → single `.json` file with the whole array
- Import vault (NSOpenPanel) → merges, dedupes by id

### Theme
- Three modes: System (default), Light, Dark
- Setting persisted in UserDefaults
- Apply with `NSApp.appearance` so it propagates everywhere natively

## Native macOS features to lean into
- **Global hotkey** (⌃⌥⌘J by default, configurable): opens the popover from anywhere. Use a small wrapper around Carbon's `RegisterEventHotKey` (or the `HotKey` SPM package if dependency justified).
- **Services menu**: register a "Send to JSON Vault" service so selected text in any app can be cleaned and saved (advanced; defer to v1.1 if time-bound).
- **Drag & drop**: drop a `.json` file on the menu bar icon or vault window → import.
- **Notifications**: subtle UNUserNotification when saving via hotkey from another app.
- **Open Recent**: standard "File > Open Recent" menu in the menu bar.
- **Universal Clipboard / Continuity**: works for free since we read NSPasteboard.

## Visual language
- macOS native: SF Pro Text/Display, SF Mono for JSON, NSVisualEffectView (`.sidebar`, `.menu`, `.popover` materials) for backgrounds, hairline dividers (0.5px), system accent color, system control sizes.
- No custom traffic lights — let the OS draw them via `NSWindow`.
- Subtle spring animations on expand/collapse and pane transitions.
- Avoid heavy custom styling; the goal is "this feels like an Apple-made app."

## Build & run
- Single Xcode project: `JSONVault.xcodeproj`
- Scheme: `JSONVault` (Debug + Release)
- Bundle ID: `com.raul.jsonvault`
- Code signing: development team set to None initially, user fills in their own
- Distribution: a Release build creates a `.app` bundle in `build/`. A `make dmg` or shell script packages it into a DMG with a styled background and Applications symlink.

## Conventions
- File header: short `//` comment with the file's responsibility, no copyright boilerplate
- No force unwraps in non-test code. Use `guard let`, `if let`, or fail loudly with a logged error
- Localization-ready: all user-visible strings go through `String(localized:)`. Default locale English; Spanish localization included.
- Logging via `os.Logger` with subsystem `com.raul.jsonvault`
- Unit tests for the cleaner (this is the part most likely to regress): a `JSONCleanerTests.swift` with at least 10 cases including the logcat split-key case from above.

## Out of scope for v1
- iCloud sync (deferred to v1.1)
- Quick Look plugin
- Services menu integration (deferred to v1.1)
- Menu bar icon customization beyond the default
- Auto-update (Sparkle integration)

## Definition of done for v1
- App builds and runs on macOS 14+
- Menu bar icon appears, left-click opens popover, popover cleans pasted logcat correctly (the split-key case must pass)
- ⌘↩ saves an entry, ⌘⇧O opens vault window
- Vault window: sidebar list, search, open entry, view JSON tree with collapse/expand, copy path, internal search
- Compare mode: open two entries, see diff highlights, diff counts at bottom
- Theme switch works (System / Light / Dark)
- Export and import vault
- Global hotkey opens popover from any app
- All cleaner unit tests pass
- No console errors or warnings on a clean build
