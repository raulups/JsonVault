# Changelog

All notable changes to JSON Vault are documented here.

## [Unreleased]

### Added
- Step G: Theme switching (System / Light / Dark) persisted to UserDefaults
- Step G: Global hotkey ⌃⌥⌘J opens the popover from any app (Carbon RegisterEventHotKey)
- Step G: "Open Vault →" button in popover bottom bar (⌘⇧O)
- Step G: Save confirmation — button turns green for 1.5 s after saving
- Step G: ⌘K clears the popover input
- Step G: ⌥E / ⌥C expand/collapse all in the JSON tree view
- Step G: "Paste & Save from Clipboard" context menu item now functional
- Step G: Settings window with appearance and hotkey rows
- Step G: ThemeSwitch in both the popover header and vault window toolbar

### Fixed
- "Open Vault Window" context menu item and ⌘⇧O shortcut now work correctly
- Settings… context menu item now opens the Settings window
- `NSApp.activate(ignoringOtherApps:)` replaced with `NSApp.activate()` (macOS 14+)

## [0.6.0] — Step F

### Added
- JSONDiffer: structural diff by JSON path (added / removed / changed)
- Compare mode: two panes side by side with diff tints
- DiffBar: floating bottom bar showing +N / -N / ~N counts with "Clear diff"
- VaultViewModel: `compareMode`, `selectedEntryB`, `diffResult`, `toggleCompare()`
- ⌘D keyboard shortcut to toggle compare mode
- Drag & drop between panes to assign entries

## [0.5.0] — Step E

### Added
- PaneView: entry content pane with header, inline search, JSON tree, raw toggle, delete
- JSONTreeView: collapsible tree with palette colors, diff tints, hover copy-path, search
- EntryRowView: sidebar row with star, rename (inline), duplicate, delete, drag support
- VaultWindow: NavigationSplitView with sidebar + one or two panes
- VaultViewModel: full CRUD via VaultStorage, search filter, star, rename, duplicate
- Color palette (Color+Palette.swift): vaultBg, vaultPrimary, vaultGreen, vaultRed, etc.

## [0.4.0] — Step D

### Added
- VaultStorage actor: atomic JSON persistence at ~/Library/Application Support/JSON Vault/vault.json
- Entry model with UUID, title, cleaned JSON, rawValue, size, timestamps, starred, tags
- Import vault (NSOpenPanel, merge by id) and export vault (NSSavePanel)
- VaultStorageTests: 12 passing integration tests

## [0.3.0] — Step C

### Added
- JSONTreeBuilder: builds JSONNode tree, allContainerPaths, visibleNodes
- PopoverViewModel: tree state, expand/collapse, auto-title, debounced cleaning
- PopoverView v2: modern card UI with animated tree preview, status indicator
- JSONNode model

## [0.2.0] — Step B

### Added
- JSONValue Codable/Equatable enum wrapping Any JSON
- JSONCleaner: logcat (including split-key), iOS syslog, Docker, log-level stripping
- CleanResult model with transforms array
- JSONCleanerTests: 13 passing unit tests including the OkHttp split-key case

## [0.1.0] — Step A

### Added
- Xcode project skeleton: JSONVault.xcodeproj, targets JSONVault + JSONVaultTests
- App entry point, AppDelegate, MenuBarController (NSStatusItem + NSPopover)
- Info.plist with LSUIElement = true (menu bar only, no Dock icon)
