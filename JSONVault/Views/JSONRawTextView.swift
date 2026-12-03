// Read-only, selectable raw JSON (NSTextView) with background syntax colouring and search highlights.

import SwiftUI
import AppKit

struct JSONRawTextView: NSViewRepresentable {
    /// Identity of the text; colouring is recomputed only when it changes.
    let textID: UUID
    let text: String
    var matches: [NSRange] = []
    var currentMatch: Int?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let textView = RawJSONTextView(frame: .zero)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        scroll.documentView = textView

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.allowsUndo = false
        textView.usesFindBar = false
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.font = Coordinator.font
        textView.textColor = .vaultText
        context.coordinator.textView = textView
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.update(textID: textID, text: text, matches: matches, currentMatch: currentMatch)
    }

    @MainActor
    final class Coordinator {
        static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        /// Highlighting every match is capped; navigation still reaches all of them.
        private static let maxPaintedMatches = 5000

        weak var textView: NSTextView?
        private var textID: UUID?
        private var matches: [NSRange] = []
        private var currentMatch: Int?
        private var colorTask: Task<Void, Never>?

        func update(textID: UUID, text: String, matches: [NSRange], currentMatch: Int?) {
            guard let textView else { return }
            if textID != self.textID {
                self.textID = textID
                colorTask?.cancel()
                textView.string = text
                textView.font = Self.font
                textView.textColor = .vaultText
                self.matches = []
                self.currentMatch = nil
                scheduleColoring(text)
            }
            if matches != self.matches {
                self.matches = matches
                self.currentMatch = nil // new result set: re-focus even if the index is unchanged
                paintMatches()
            }
            if currentMatch != self.currentMatch {
                self.currentMatch = currentMatch
                focusCurrentMatch()
            }
        }

        private func scheduleColoring(_ text: String) {
            let expectedID = textID
            colorTask = Task { [weak self] in
                let runs = await Task.detached(priority: .userInitiated) {
                    JSONSyntaxScanner.runs(in: text)
                }.value
                guard let self, !Task.isCancelled, self.textID == expectedID,
                      let storage = self.textView?.textStorage, storage.length == (text as NSString).length
                else { return }
                storage.beginEditing()
                for run in runs {
                    storage.addAttribute(.foregroundColor, value: run.kind.color, range: run.range)
                }
                storage.endEditing()
                self.paintMatches()
            }
        }

        private func paintMatches() {
            guard let layoutManager = textView?.layoutManager, let storage = textView?.textStorage else { return }
            let full = NSRange(location: 0, length: storage.length)
            layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
            let color = NSColor.vaultPrimary.withAlphaComponent(0.35)
            for range in matches.prefix(Self.maxPaintedMatches) where NSMaxRange(range) <= storage.length {
                layoutManager.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
            }
        }

        private func focusCurrentMatch() {
            guard let textView, let index = currentMatch, matches.indices.contains(index) else { return }
            let range = matches[index]
            guard NSMaxRange(range) <= (textView.string as NSString).length else { return }
            textView.setSelectedRange(range)
            textView.scrollRangeToVisible(range)
            textView.showFindIndicator(for: range)
        }
    }
}

// MARK: - Text view subclass (⌘C / ⌘A without relying on an Edit menu)

final class RawJSONTextView: NSTextView {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "c": copy(nil); return true
        case "a": selectAll(nil); return true
        default:  return super.performKeyEquivalent(with: event)
        }
    }
}

// MARK: - Syntax scanner

/// Single pass over UTF-16 code units producing colour runs for formatted JSON text.
enum JSONSyntaxScanner {
    enum Kind: Sendable {
        case key, string, number, literal, bracket

        @MainActor var color: NSColor {
            switch self {
            case .key:     return .jsonKey
            case .string:  return .jsonString
            case .number:  return .jsonNumber
            case .literal: return .jsonBool
            case .bracket: return .jsonBracket
            }
        }
    }

    struct Run: Sendable {
        let range: NSRange
        let kind: Kind
    }

    static func runs(in text: String) -> [Run] {
        let units = Array(text.utf16)
        var runs: [Run] = []
        var i = 0
        let quote = UInt16(UInt8(ascii: "\""))
        let backslash = UInt16(UInt8(ascii: "\\"))

        while i < units.count {
            let c = units[i]
            switch c {
            case quote:
                let start = i
                i += 1
                while i < units.count, units[i] != quote {
                    i += units[i] == backslash ? 2 : 1
                }
                i = min(i + 1, units.count)
                var j = i
                while j < units.count, isWhitespace(units[j]) { j += 1 }
                let isKey = j < units.count && units[j] == UInt16(UInt8(ascii: ":"))
                runs.append(Run(range: NSRange(location: start, length: i - start), kind: isKey ? .key : .string))
            case UInt16(UInt8(ascii: "{")), UInt16(UInt8(ascii: "}")),
                 UInt16(UInt8(ascii: "[")), UInt16(UInt8(ascii: "]")):
                runs.append(Run(range: NSRange(location: i, length: 1), kind: .bracket))
                i += 1
            case UInt16(UInt8(ascii: "-")), UInt16(UInt8(ascii: "0"))...UInt16(UInt8(ascii: "9")):
                let start = i
                while i < units.count, isNumberUnit(units[i]) { i += 1 }
                runs.append(Run(range: NSRange(location: start, length: i - start), kind: .number))
            case UInt16(UInt8(ascii: "t")), UInt16(UInt8(ascii: "f")), UInt16(UInt8(ascii: "n")):
                let start = i
                while i < units.count, isLetter(units[i]) { i += 1 }
                runs.append(Run(range: NSRange(location: start, length: i - start), kind: .literal))
            default:
                i += 1
            }
        }
        return runs
    }

    private static func isWhitespace(_ u: UInt16) -> Bool {
        u == 0x20 || u == 0x09 || u == 0x0A || u == 0x0D
    }

    private static func isNumberUnit(_ u: UInt16) -> Bool {
        (u >= 0x30 && u <= 0x39) || u == 0x2D || u == 0x2B || u == 0x2E || u == 0x65 || u == 0x45
    }

    private static func isLetter(_ u: UInt16) -> Bool {
        u >= 0x61 && u <= 0x7A
    }
}
