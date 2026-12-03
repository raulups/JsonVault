
import XCTest
@testable import JSONVault

final class JSONParserTests: XCTestCase {

    // MARK: - Parser

    func testParsesAllValueTypesPreservingOrder() throws {
        let value = try JSONParser.parse(#"{"s":"x","n":-1.5e3,"t":true,"f":false,"z":null,"a":[1,{}],"o":{}}"#)
        guard case .object(let members) = value else { return XCTFail("Expected object") }
        XCTAssertEqual(members.map(\.key), ["s", "n", "t", "f", "z", "a", "o"])
        XCTAssertEqual(value["n"], .number("-1.5e3"))
        XCTAssertEqual(value["a"], .array([.number("1"), .object([])]))
    }

    func testDecodesEscapesAndSurrogatePairs() throws {
        let value = try JSONParser.parse(#""a\"b\\c\/d\né😀""#)
        XCTAssertEqual(value, .string("a\"b\\c/d\né😀"))
    }

    func testRejectsTrailingComma() {
        XCTAssertThrowsError(try JSONParser.parse(#"{"a":1,}"#))
    }

    func testRejectsInvalidNumbers() {
        for bad in ["01", "1.", "-", ".5", "1e"] {
            XCTAssertThrowsError(try JSONParser.parse(bad), bad)
        }
    }

    func testErrorReportsLineAndColumn() {
        XCTAssertThrowsError(try JSONParser.parse("{\n  \"a\": tru\n}")) { error in
            guard let error = error as? JSONParseError else { return XCTFail("Wrong error type") }
            XCTAssertEqual(error.line, 2)
        }
    }

    func testRejectsExcessiveNesting() {
        let deep = String(repeating: "[", count: JSONParser.maxDepth + 1)
            + String(repeating: "]", count: JSONParser.maxDepth + 1)
        XCTAssertThrowsError(try JSONParser.parse(deep))
    }

    func testKeepsDuplicateKeys() throws {
        let value = try JSONParser.parse(#"{"a":1,"a":2}"#)
        guard case .object(let members) = value else { return XCTFail("Expected object") }
        XCTAssertEqual(members.count, 2)
    }

    // MARK: - Formatter

    func testFormatterRoundTripsExactly() throws {
        let source = """
        {
          "url": "https://x.io/a",
          "n": 1.50,
          "list": [
            true,
            null
          ],
          "empty": {},
          "esc": "line\\nbreak \\"q\\""
        }
        """
        XCTAssertEqual(JSONFormatter.format(try JSONParser.parse(source)), source)
    }

    func testFormatterMinified() throws {
        let value = try JSONParser.parse(#"{ "a" : [ 1 , 2 ] }"#)
        XCTAssertEqual(JSONFormatter.format(value, pretty: false), #"{"a":[1,2]}"#)
    }

    // MARK: - Search

    func testSearchFindsKeysAndAllScalarTypes() throws {
        let value = try JSONParser.parse(#"{"userId":42,"name":"Ann","active":true,"tags":["admin"]}"#)
        XCTAssertEqual(JSONSearch.paths(in: value, query: "user"), ["$.userId"])
        XCTAssertEqual(JSONSearch.paths(in: value, query: "42"), ["$.userId"])
        XCTAssertEqual(JSONSearch.paths(in: value, query: "TRUE"), ["$.active"])
        XCTAssertEqual(JSONSearch.paths(in: value, query: "admin"), ["$.tags[0]"])
        XCTAssertTrue(JSONSearch.paths(in: value, query: "  ").isEmpty)
    }

    func testRawSearchFindsAllOccurrences() {
        let ranges = JSONSearch.ranges(in: #"{"a":"x","b":"X"}"#, query: "x")
        XCTAssertEqual(ranges.count, 2)
    }

    // MARK: - JSONPath

    func testJSONPathQuotesSpecialKeys() {
        XCTAssertEqual(JSONPath.child("$", key: "plain_key1"), "$.plain_key1")
        XCTAssertEqual(JSONPath.child("$", key: "with space"), "$['with space']")
        XCTAssertEqual(JSONPath.child("$", key: "it's"), "$['it\\'s']")
        XCTAssertTrue(JSONPath.isDescendant("$.a.b", of: "$.a"))
        XCTAssertFalse(JSONPath.isDescendant("$.ab", of: "$.a"))
    }
}
