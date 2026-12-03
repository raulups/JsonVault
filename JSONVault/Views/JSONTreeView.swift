// Native JSON tree (NSOutlineView): reused rows, lazy children, multi-selection with ⌘C,
// context menu (copy value / key+value / path), diff + search highlighting and reveal.

import SwiftUI
import AppKit

enum PaneRole: Sendable { case a, b }

/// One-shot instruction for the tree. A fresh `id` makes the same action run again.
struct TreeCommand: Equatable {
    enum Action: Equatable {
        case expandAll
        case collapseAll
        case reveal(String)
    }
    let action: Action
    let id = UUID()
}

struct JSONTreeView: NSViewRepresentable {
    let document: JSONDocument?
    var highlights: DiffHighlights = .empty
    var searchMatches: Set<String> = []
    var command: TreeCommand?
    var compact = false

    func makeCoordinator() -> JSONTreeCoordinator {
        JSONTreeCoordinator(compact: compact)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let coordinator = context.coordinator
        let outline = JSONOutlineView()
        outline.headerView = nil
        outline.style = .plain
        outline.backgroundColor = .clear
        outline.rowHeight = compact ? 18 : 22
        outline.indentationPerLevel = 14
        outline.allowsMultipleSelection = true
        outline.autoresizesOutlineColumn = false
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.intercellSpacing = NSSize(width: 0, height: 0)
        outline.focusRingType = .none

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("value"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column

        outline.dataSource = coordinator
        outline.delegate = coordinator
        outline.target = coordinator
        outline.doubleAction = #selector(JSONTreeCoordinator.handleDoubleClick(_:))
        outline.menu = coordinator.makeContextMenu()
        outline.onCopy = { [weak coordinator] in coordinator?.copySelection() }
        outline.onQuickLook = { [weak coordinator] in coordinator?.showSelectedValue() }

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false

        coordinator.outline = outline
        coordinator.ignoreCommand(command)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.update(
            document: document,
            highlights: highlights,
            searchMatches: searchMatches,
            command: command
        )
    }
}

// MARK: - Coordinator

@MainActor
final class JSONTreeCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate {
    weak var outline: JSONOutlineView?

    private let compact: Bool
    private var document: JSONDocument?
    private var topLevel: [JSONTreeItem] = []
    private var highlights = DiffHighlights.empty
    private var searchMatches: Set<String> = []
    private var lastCommandID: UUID?

    private static let cellID = NSUserInterfaceItemIdentifier("JSONTreeCell")
    /// Initial auto-expansion stops before the tree shows more rows than this.
    private static let initialRowBudget = 300
    private static let diffExpansionRowBudget = 3000

    init(compact: Bool) {
        self.compact = compact
    }

    func ignoreCommand(_ command: TreeCommand?) {
        lastCommandID = command?.id
    }

    func update(
        document: JSONDocument?,
        highlights: DiffHighlights,
        searchMatches: Set<String>,
        command: TreeCommand?
    ) {
        guard let outline else { return }

        if document !== self.document {
            self.document = document
            self.highlights = highlights
            self.searchMatches = searchMatches
            if let document {
                let root = JSONTreeItem.root(document.value)
                topLevel = root.isExpandable ? root.children : [root]
            } else {
                topLevel = []
            }
            outline.reloadData()
            applyInitialExpansion()
        } else {
            var rowsChanged = false
            if highlights != self.highlights {
                self.highlights = highlights
                rowsChanged = true
                expandToChanges()
            }
            if searchMatches != self.searchMatches {
                self.searchMatches = searchMatches
                rowsChanged = true
            }
            if rowsChanged { refreshRowViews() }
        }

        if let command, command.id != lastCommandID {
            lastCommandID = command.id
            perform(command.action)
        }
    }

    // MARK: Commands

    private func perform(_ action: TreeCommand.Action) {
        guard let outline else { return }
        switch action {
        case .expandAll:
            outline.expandItem(nil, expandChildren: true)
        case .collapseAll:
            outline.collapseItem(nil, collapseChildren: true)
        case .reveal(let path):
            reveal(path)
        }
    }

    private func reveal(_ path: String) {
        guard let outline else { return }
        var candidates = topLevel
        var target: JSONTreeItem?
        while let next = candidates.first(where: { JSONPath.isDescendant(path, of: $0.path) }) {
            if next.path == path { target = next; break }
            outline.expandItem(next)
            candidates = next.children
        }
        guard let target else {
            outline.scrollRowToVisible(0)
            outline.deselectAll(nil)
            return
        }
        let row = outline.row(forItem: target)
        guard row >= 0 else { return }
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        centerRow(row)
    }

    private func centerRow(_ row: Int) {
        guard let outline, let clip = outline.enclosingScrollView?.contentView else { return }
        let rect = outline.rect(ofRow: row)
        let maxY = max(0, outline.bounds.height - clip.bounds.height)
        let y = min(max(0, rect.midY - clip.bounds.height / 2), maxY)
        clip.scroll(to: NSPoint(x: 0, y: y))
        outline.enclosingScrollView?.reflectScrolledClipView(clip)
    }

    private func applyInitialExpansion() {
        guard let outline else { return }
        var frontier = topLevel
        while true {
            let expandable = frontier.filter(\.isExpandable)
            guard !expandable.isEmpty else { break }
            let added = expandable.reduce(0) { $0 + $1.value.childCount }
            guard outline.numberOfRows + added <= Self.initialRowBudget else { break }
            expandable.forEach { outline.expandItem($0) }
            frontier = expandable.flatMap(\.children)
        }
        expandToChanges()
    }

    /// Opens every container that holds a diff so changes are visible without hunting.
    private func expandToChanges() {
        guard let outline, !highlights.containersWithChanges.isEmpty else { return }
        func visit(_ items: [JSONTreeItem]) {
            for item in items where item.isExpandable && highlights.containersWithChanges.contains(item.path) {
                guard outline.numberOfRows < Self.diffExpansionRowBudget else { return }
                outline.expandItem(item)
                visit(item.children)
            }
        }
        visit(topLevel)
    }

    private func refreshRowViews() {
        guard let outline else { return }
        outline.enumerateAvailableRowViews { rowView, row in
            guard let rowView = rowView as? JSONRowView,
                  let item = outline.item(atRow: row) as? JSONTreeItem else { return }
            self.configure(rowView, for: item)
        }
    }

    // MARK: Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let item = item as? JSONTreeItem else { return topLevel.count }
        return item.children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let item = item as? JSONTreeItem else { return topLevel[index] }
        return item.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? JSONTreeItem)?.isExpandable ?? false
    }

    // MARK: Delegate

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        let rowView = JSONRowView()
        if let item = item as? JSONTreeItem { configure(rowView, for: item) }
        return rowView
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = item as? JSONTreeItem else { return nil }
        let cell = (outlineView.makeView(withIdentifier: Self.cellID, owner: nil) as? NSTableCellView) ?? makeCell()
        cell.textField?.attributedStringValue = JSONRowText.attributed(for: item, compact: compact)
        cell.toolTip = tooltip(for: item)
        return cell
    }

    private func configure(_ rowView: JSONRowView, for item: JSONTreeItem) {
        rowView.diffKind = highlights.kinds[item.path]
        rowView.containsChanges = highlights.containersWithChanges.contains(item.path)
        rowView.isSearchMatch = searchMatches.contains(item.path)
    }

    private func makeCell() -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = Self.cellID
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        field.translatesAutoresizingMaskIntoConstraints = false
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            field.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -6),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    private func tooltip(for item: JSONTreeItem) -> String? {
        guard case .string(let s) = item.value, s.utf8.count > 60 else { return nil }
        return s.count > 2000 ? String(s.prefix(2000)) + "…" : s
    }

    // MARK: Copy

    private var selectedItems: [JSONTreeItem] {
        guard let outline else { return [] }
        return outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) as? JSONTreeItem }
    }

    /// Items the context menu acts on: the selection if the clicked row is part of it.
    private var menuTargetItems: [JSONTreeItem] {
        guard let outline else { return [] }
        let clicked = outline.clickedRow
        guard clicked >= 0 else { return selectedItems }
        if outline.selectedRowIndexes.contains(clicked) { return selectedItems }
        return (outline.item(atRow: clicked) as? JSONTreeItem).map { [$0] } ?? []
    }

    func copySelection() {
        copy(Self.valueText(selectedItems))
    }

    private func copy(_ text: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// One item → its value (strings unquoted). Several → "key": value lines, ready to paste into JSON.
    static func valueText(_ items: [JSONTreeItem]) -> String {
        if items.count == 1, let item = items.first {
            if case .string(let s) = item.value { return s }
            return JSONFormatter.format(item.value)
        }
        return items.map(keyValueText).joined(separator: ",\n")
    }

    static func keyValueText(_ item: JSONTreeItem) -> String {
        let value = JSONFormatter.format(item.value)
        if case .key(let key) = item.label { return "\(JSONFormatter.quote(key)): \(value)" }
        return value
    }

    // MARK: Context menu

    func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let items = menuTargetItems
        guard !items.isEmpty else { return }

        addItem(to: menu, String(localized: "Copy Value", comment: "Tree context menu"), #selector(menuCopyValue))
        addItem(to: menu, String(localized: "Copy Key and Value", comment: "Tree context menu"), #selector(menuCopyKeyValue))
        if items.count == 1 {
            addItem(to: menu, String(localized: "Copy Path", comment: "Tree context menu"), #selector(menuCopyPath))
            addItem(to: menu, String(localized: "Show Full Value", comment: "Tree context menu"), #selector(menuShowValue))
            if let item = items.first, Self.url(in: item) != nil {
                addItem(to: menu, String(localized: "Open Link", comment: "Tree context menu"), #selector(menuOpenLink))
            }
            if let item = items.first, item.isExpandable {
                menu.addItem(.separator())
                addItem(to: menu, String(localized: "Expand Children", comment: "Tree context menu"), #selector(menuExpandChildren))
                addItem(to: menu, String(localized: "Collapse Children", comment: "Tree context menu"), #selector(menuCollapseChildren))
            }
        }
    }

    private func addItem(to menu: NSMenu, _ title: String, _ action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func menuCopyValue() { copy(Self.valueText(menuTargetItems)) }

    @objc private func menuCopyKeyValue() {
        copy(menuTargetItems.map(Self.keyValueText).joined(separator: ",\n"))
    }

    @objc private func menuCopyPath() { copy(menuTargetItems.first?.path ?? "") }

    @objc private func menuShowValue() {
        guard let outline, let item = menuTargetItems.first else { return }
        showValuePopover(for: item, row: outline.row(forItem: item))
    }

    @objc private func menuOpenLink() {
        guard let item = menuTargetItems.first, let url = Self.url(in: item) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func menuExpandChildren() {
        guard let item = menuTargetItems.first else { return }
        outline?.expandItem(item, expandChildren: true)
    }

    @objc private func menuCollapseChildren() {
        guard let item = menuTargetItems.first else { return }
        outline?.collapseItem(item, collapseChildren: true)
    }

    private static func url(in item: JSONTreeItem) -> URL? {
        guard case .string(let s) = item.value,
              s.hasPrefix("http://") || s.hasPrefix("https://") else { return nil }
        return URL(string: s)
    }

    // MARK: Full value popover

    @objc func handleDoubleClick(_ sender: Any?) {
        guard let outline else { return }
        let row = outline.clickedRow
        guard row >= 0, let item = outline.item(atRow: row) as? JSONTreeItem else { return }
        if item.isExpandable {
            outline.isItemExpanded(item) ? outline.collapseItem(item) : outline.expandItem(item)
        } else {
            showValuePopover(for: item, row: row)
        }
    }

    func showSelectedValue() {
        guard let outline, let item = selectedItems.first else { return }
        showValuePopover(for: item, row: outline.row(forItem: item))
    }

    private func showValuePopover(for item: JSONTreeItem, row: Int) {
        guard let outline, row >= 0 else { return }
        let scroll = NSTextView.scrollableTextView()
        guard let textView = scroll.documentView as? NSTextView else { return }
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = .vaultText
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.string = Self.valueText([item])
        scroll.drawsBackground = false
        scroll.frame = NSRect(x: 0, y: 0, width: 460, height: 260)

        let controller = NSViewController()
        controller.view = scroll
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.contentSize = scroll.frame.size
        popover.show(relativeTo: outline.rect(ofRow: row), of: outline, preferredEdge: .maxY)
        textView.window?.makeFirstResponder(textView)
    }
}

// MARK: - Outline subclass (keyboard)

final class JSONOutlineView: NSOutlineView {
    var onCopy: (() -> Void)?
    var onQuickLook: (() -> Void)?

    @objc func copy(_ sender: Any?) { onCopy?() }

    // The app may run without an Edit menu (menu bar extra), so handle ⌘C / ⌘A directly.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "c": onCopy?(); return true
        case "a": selectAll(nil); return true
        default:  return super.performKeyEquivalent(with: event)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " " {
            onQuickLook?()
            return
        }
        super.keyDown(with: event)
    }
}

// MARK: - Row view (diff + search tint)

final class JSONRowView: NSTableRowView {
    var diffKind: DiffChange.Kind? { didSet { if oldValue != diffKind { needsDisplay = true } } }
    var containsChanges = false { didSet { if oldValue != containsChanges { needsDisplay = true } } }
    var isSearchMatch = false { didSet { if oldValue != isSearchMatch { needsDisplay = true } } }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 1), xRadius: 4, yRadius: 4)
        if let diffKind {
            Self.color(for: diffKind).withAlphaComponent(0.16).setFill()
            shape.fill()
            Self.color(for: diffKind).setFill()
            NSRect(x: 4, y: 3, width: 3, height: bounds.height - 6).fill()
        } else if containsChanges {
            NSColor.vaultPrimary.withAlphaComponent(0.55).setFill()
            NSRect(x: 4, y: 5, width: 2, height: bounds.height - 10).fill()
        }
        if isSearchMatch {
            NSColor.vaultPrimary.withAlphaComponent(0.28).setFill()
            shape.fill()
        }
    }

    static func color(for kind: DiffChange.Kind) -> NSColor {
        switch kind {
        case .added:   return .jsonKey
        case .removed: return .jsonString
        case .changed: return .vaultPrimary
        }
    }
}

// MARK: - Row text

enum JSONRowText {
    private static let maxStringPreview = 300

    static func attributed(for item: JSONTreeItem, compact: Bool) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(ofSize: compact ? 11 : 12, weight: .regular)
        let out = NSMutableAttributedString()
        func add(_ text: String, _ color: NSColor, underline: Bool = false) {
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            if underline { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            out.append(NSAttributedString(string: text, attributes: attrs))
        }

        switch item.label {
        case .key(let key): add(key, .jsonKey); add(": ", .vaultTextFaint)
        case .index(let i): add("\(i): ", .vaultTextFaint)
        case .none:         break
        }

        switch item.value {
        case .null:
            add("null", .vaultTextFaint)
        case .bool(let b):
            add(b ? "true" : "false", .jsonBool)
        case .number(let n):
            add(n, .jsonNumber)
        case .string(let s):
            let isLink = s.hasPrefix("http://") || s.hasPrefix("https://")
            let preview = s.utf8.count > maxStringPreview ? String(s.prefix(maxStringPreview)) + "…" : s
            add(JSONFormatter.quote(preview), isLink ? .jsonBool : .jsonString, underline: isLink)
        case .array(let items):
            if items.isEmpty { add("[]", .jsonBracket) } else {
                add("[ ", .jsonBracket)
                add(String(localized: "\(items.count) items", comment: "Tree: collapsed array summary"), .vaultTextFaint)
                add(" ]", .jsonBracket)
            }
        case .object(let members):
            if members.isEmpty { add("{}", .jsonBracket) } else {
                add("{ ", .jsonBracket)
                add(String(localized: "\(members.count) keys", comment: "Tree: collapsed object summary"), .vaultTextFaint)
                add(" }", .jsonBracket)
            }
        }
        return out
    }
}
