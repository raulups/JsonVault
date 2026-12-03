// Strict RFC 8259 parser producing order-preserving JSONValue trees with precise error locations.

import Foundation

struct JSONParseError: Error, Equatable, Sendable {
    let message: String
    /// UTF-8 byte offset where parsing failed.
    let offset: Int
    let line: Int
    let column: Int

    var localizedDescription: String {
        String(
            format: String(localized: "%@ (line %lld, column %lld)",
                           comment: "Parse error with location: message, line, column"),
            message, line, column
        )
    }
}

enum JSONParser {
    static let maxDepth = 512

    static func parse(_ text: String) throws -> JSONValue {
        var parser = Parser(bytes: Array(text.utf8))
        return try parser.parseDocument()
    }

    static func isValid(_ text: String) -> Bool {
        (try? parse(text)) != nil
    }
}

// MARK: - Implementation

private struct Parser {
    let bytes: [UInt8]
    var index = 0
    var depth = 0

    init(bytes: [UInt8]) { self.bytes = bytes }

    mutating func parseDocument() throws -> JSONValue {
        skipWhitespace()
        let value = try parseValue()
        skipWhitespace()
        guard index == bytes.count else {
            throw failure(String(localized: "Unexpected content after the JSON value",
                                 comment: "Parse error: trailing garbage"))
        }
        return value
    }

    // MARK: Values

    private mutating func parseValue() throws -> JSONValue {
        guard index < bytes.count else { throw unexpectedEnd() }
        switch bytes[index] {
        case UInt8(ascii: "{"): return try parseObject()
        case UInt8(ascii: "["): return try parseArray()
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "t"): try expectLiteral("true");  return .bool(true)
        case UInt8(ascii: "f"): try expectLiteral("false"); return .bool(false)
        case UInt8(ascii: "n"): try expectLiteral("null");  return .null
        case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
            return .number(try parseNumber())
        default:
            throw unexpectedCharacter()
        }
    }

    private mutating func parseObject() throws -> JSONValue {
        try enterContainer()
        defer { depth -= 1 }
        index += 1 // {
        var members: [JSONMember] = []
        skipWhitespace()
        if peek == UInt8(ascii: "}") { index += 1; return .object(members) }

        while true {
            skipWhitespace()
            guard peek == UInt8(ascii: "\"") else {
                throw index < bytes.count
                    ? failure(String(localized: "Expected a quoted key", comment: "Parse error"))
                    : unexpectedEnd()
            }
            let key = try parseString()
            skipWhitespace()
            guard peek == UInt8(ascii: ":") else {
                throw index < bytes.count
                    ? failure(String(localized: "Expected “:” after key", comment: "Parse error"))
                    : unexpectedEnd()
            }
            index += 1
            skipWhitespace()
            members.append(JSONMember(key: key, value: try parseValue()))
            skipWhitespace()
            switch peek {
            case UInt8(ascii: ","): index += 1
            case UInt8(ascii: "}"): index += 1; return .object(members)
            case nil: throw unexpectedEnd()
            default:
                throw failure(String(localized: "Expected “,” or “}”", comment: "Parse error"))
            }
        }
    }

    private mutating func parseArray() throws -> JSONValue {
        try enterContainer()
        defer { depth -= 1 }
        index += 1 // [
        var items: [JSONValue] = []
        skipWhitespace()
        if peek == UInt8(ascii: "]") { index += 1; return .array(items) }

        while true {
            skipWhitespace()
            items.append(try parseValue())
            skipWhitespace()
            switch peek {
            case UInt8(ascii: ","): index += 1
            case UInt8(ascii: "]"): index += 1; return .array(items)
            case nil: throw unexpectedEnd()
            default:
                throw failure(String(localized: "Expected “,” or “]”", comment: "Parse error"))
            }
        }
    }

    // MARK: Strings

    private mutating func parseString() throws -> String {
        index += 1 // opening quote
        let start = index
        // Fast path: no escapes.
        while index < bytes.count {
            let c = bytes[index]
            if c == UInt8(ascii: "\"") {
                let s = String(decoding: bytes[start..<index], as: UTF8.self)
                index += 1
                return s
            }
            if c == UInt8(ascii: "\\") { break }
            if c < 0x20 { throw controlCharacter() }
            index += 1
        }
        guard index < bytes.count else { throw unexpectedEnd() }

        var buffer = Array(bytes[start..<index])
        while index < bytes.count {
            let c = bytes[index]
            switch c {
            case UInt8(ascii: "\""):
                index += 1
                return String(decoding: buffer, as: UTF8.self)
            case UInt8(ascii: "\\"):
                index += 1
                try appendEscape(into: &buffer)
            default:
                if c < 0x20 { throw controlCharacter() }
                buffer.append(c)
                index += 1
            }
        }
        throw unexpectedEnd()
    }

    private mutating func appendEscape(into buffer: inout [UInt8]) throws {
        guard let c = peek else { throw unexpectedEnd() }
        index += 1
        switch c {
        case UInt8(ascii: "\""): buffer.append(c)
        case UInt8(ascii: "\\"): buffer.append(c)
        case UInt8(ascii: "/"):  buffer.append(c)
        case UInt8(ascii: "b"):  buffer.append(0x08)
        case UInt8(ascii: "f"):  buffer.append(0x0C)
        case UInt8(ascii: "n"):  buffer.append(0x0A)
        case UInt8(ascii: "r"):  buffer.append(0x0D)
        case UInt8(ascii: "t"):  buffer.append(0x09)
        case UInt8(ascii: "u"):
            var scalarValue = try parseHex4()
            if (0xD800...0xDBFF).contains(scalarValue),
               peek == UInt8(ascii: "\\"),
               index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "u") {
                let save = index
                index += 2
                let low = try parseHex4()
                if (0xDC00...0xDFFF).contains(low) {
                    scalarValue = 0x10000 + ((scalarValue - 0xD800) << 10) + (low - 0xDC00)
                } else {
                    index = save
                }
            }
            let scalar = Unicode.Scalar(scalarValue) ?? "\u{FFFD}"
            buffer.append(contentsOf: Array(String(Character(scalar)).utf8))
        default:
            index -= 1
            throw failure(String(localized: "Invalid escape sequence", comment: "Parse error"))
        }
    }

    private mutating func parseHex4() throws -> UInt32 {
        guard index + 4 <= bytes.count else { throw unexpectedEnd() }
        var value: UInt32 = 0
        for _ in 0..<4 {
            let c = bytes[index]
            let digit: UInt32
            switch c {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt32(c - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt32(c - UInt8(ascii: "a") + 10)
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt32(c - UInt8(ascii: "A") + 10)
            default:
                throw failure(String(localized: "Invalid \\u escape", comment: "Parse error"))
            }
            value = value * 16 + digit
            index += 1
        }
        return value
    }

    // MARK: Numbers

    private mutating func parseNumber() throws -> String {
        let start = index
        if peek == UInt8(ascii: "-") { index += 1 }
        guard let first = peek, isDigit(first) else { throw invalidNumber() }
        if first == UInt8(ascii: "0") {
            index += 1
        } else {
            consumeDigits()
        }
        if peek == UInt8(ascii: ".") {
            index += 1
            guard let c = peek, isDigit(c) else { throw invalidNumber() }
            consumeDigits()
        }
        if peek == UInt8(ascii: "e") || peek == UInt8(ascii: "E") {
            index += 1
            if peek == UInt8(ascii: "+") || peek == UInt8(ascii: "-") { index += 1 }
            guard let c = peek, isDigit(c) else { throw invalidNumber() }
            consumeDigits()
        }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }

    private mutating func consumeDigits() {
        while let c = peek, isDigit(c) { index += 1 }
    }

    private func isDigit(_ c: UInt8) -> Bool {
        c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9")
    }

    // MARK: Helpers

    private var peek: UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func skipWhitespace() {
        while index < bytes.count {
            switch bytes[index] {
            case 0x20, 0x09, 0x0A, 0x0D: index += 1
            default: return
            }
        }
    }

    private mutating func expectLiteral(_ literal: StaticString) throws {
        let count = literal.utf8CodeUnitCount
        guard index + count <= bytes.count else { throw unexpectedEnd() }
        let expected = UnsafeBufferPointer(start: literal.utf8Start, count: count)
        for (offset, byte) in expected.enumerated() where bytes[index + offset] != byte {
            index += offset
            throw unexpectedCharacter()
        }
        index += count
    }

    private mutating func enterContainer() throws {
        depth += 1
        if depth > JSONParser.maxDepth {
            throw failure(String(localized: "Nesting is too deep", comment: "Parse error"))
        }
    }

    // MARK: Errors

    private func unexpectedEnd() -> JSONParseError {
        failure(String(localized: "Unexpected end of input — the JSON looks truncated",
                       comment: "Parse error"))
    }

    private func unexpectedCharacter() -> JSONParseError {
        let scalar = String(decoding: bytes[index..<min(index + 4, bytes.count)], as: UTF8.self)
            .first.map(String.init) ?? "?"
        return failure(String(
            format: String(localized: "Unexpected character “%@”", comment: "Parse error"),
            scalar
        ))
    }

    private func controlCharacter() -> JSONParseError {
        failure(String(localized: "Unescaped control character inside a string",
                       comment: "Parse error"))
    }

    private func invalidNumber() -> JSONParseError {
        failure(String(localized: "Invalid number", comment: "Parse error"))
    }

    private func failure(_ message: String) -> JSONParseError {
        var line = 1
        var column = 1
        let end = min(index, bytes.count)
        for byte in bytes[0..<end] {
            if byte == 0x0A {
                line += 1
                column = 1
            } else if byte & 0xC0 != 0x80 { // count scalars, not continuation bytes
                column += 1
            }
        }
        return JSONParseError(message: message, offset: index, line: line, column: column)
    }
}
