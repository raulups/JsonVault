
import XCTest
@testable import JSONVault

final class JSONDifferTests: XCTestCase {

    private func json(_ text: String) -> JSONValue {
        do { return try JSONParser.parse(text) } catch {
            XCTFail("Invalid test JSON: \(error)")
            return .null
        }
    }

    private func diff(_ lhs: String, _ rhs: String) -> DiffResult {
        JSONDiffer.diff(json(lhs), json(rhs))
    }

    // MARK: - Identity

    func testIdenticalObjectsProduceNoChanges() {
        XCTAssertTrue(diff(#"{"key":"value"}"#, #"{"key":"value"}"#).isEmpty)
    }

    func testIdenticalArraysProduceNoChanges() {
        XCTAssertTrue(diff("[1,2]", "[1,2]").isEmpty)
    }

    func testKeyOrderDoesNotMatter() {
        XCTAssertTrue(diff(#"{"a":1,"b":2}"#, #"{"b":2,"a":1}"#).isEmpty)
    }

    func testEquivalentNumbersAreEqual() {
        XCTAssertTrue(diff(#"{"n":1}"#, #"{"n":1.0}"#).isEmpty)
    }

    // MARK: - Objects

    func testAddedKeyInObject() {
        let result = diff(#"{"a":"1"}"#, #"{"a":"1","b":"2"}"#)
        XCTAssertEqual(result.changes.count, 1)
        let change = result.changes[0]
        XCTAssertEqual(change.kind, .added)
        XCTAssertEqual(change.rhsPath, "$.b")
        XCTAssertEqual(change.lhsPath, "$")
        XCTAssertEqual(change.newValue, .string("2"))
    }

    func testRemovedKeyInObject() {
        let result = diff(#"{"a":"1","b":"2"}"#, #"{"a":"1"}"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .removed)
        XCTAssertEqual(result.changes[0].lhsPath, "$.b")
        XCTAssertEqual(result.changes[0].rhsPath, "$")
    }

    func testChangedValueInObject() {
        let result = diff(#"{"x":1}"#, #"{"x":2}"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .changed)
        XCTAssertEqual(result.changes[0].lhsPath, "$.x")
        XCTAssertEqual(result.changes[0].oldValue, .number("1"))
        XCTAssertEqual(result.changes[0].newValue, .number("2"))
    }

    func testNestedObjectChangeMarksAncestors() {
        let result = diff(#"{"outer":{"inner":"old"}}"#, #"{"outer":{"inner":"new"}}"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].lhsPath, "$.outer.inner")
        XCTAssertEqual(result.lhs.kinds["$.outer.inner"], .changed)
        XCTAssertTrue(result.lhs.containersWithChanges.contains("$.outer"))
        XCTAssertTrue(result.rhs.containersWithChanges.contains("$"))
    }

    func testKeysNeedingQuotesUseBracketNotation() {
        let result = diff(#"{"a.b":1}"#, #"{"a.b":2}"#)
        XCTAssertEqual(result.changes.first?.lhsPath, "$['a.b']")
        XCTAssertTrue(result.lhs.containersWithChanges.contains("$"))
    }

    // MARK: - Arrays

    func testAddedItemInArray() {
        let result = diff("[1]", "[1,2]")
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .added)
        XCTAssertEqual(result.changes[0].rhsPath, "$[1]")
    }

    func testRemovedItemInArray() {
        let result = diff("[1,2]", "[1]")
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .removed)
        XCTAssertEqual(result.changes[0].lhsPath, "$[1]")
    }

    func testChangedItemInArray() {
        let result = diff(#"["a","b"]"#, #"["a","c"]"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .changed)
        XCTAssertEqual(result.changes[0].lhsPath, "$[1]")
    }

    /// Inserting at the front must not mark every following element as changed.
    func testInsertionAtFrontIsSingleAddition() {
        let result = diff("[2,3,4,5]", "[1,2,3,4,5]")
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .added)
        XCTAssertEqual(result.changes[0].rhsPath, "$[0]")
    }

    func testRemovalInMiddleUsesPerSidePaths() {
        let result = diff(#"["a","b","c"]"#, #"["a","c"]"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .removed)
        XCTAssertEqual(result.changes[0].lhsPath, "$[1]")
        XCTAssertNil(result.rhs.kinds["$[1]"], "Right-side $[1] (\"c\") is unchanged")
    }

    /// An edited object inside an array is reported field by field, not as remove + add.
    func testEditedObjectInArrayIsFieldChange() {
        let result = diff(#"[{"id":1,"v":"a"},{"id":2,"v":"b"}]"#, #"[{"id":1,"v":"a"},{"id":2,"v":"X"}]"#)
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .changed)
        XCTAssertEqual(result.changes[0].lhsPath, "$[1].v")
    }

    // MARK: - Types

    func testTypeChangeTreatedAsChanged() {
        let result = diff(#""hello""#, "42")
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .changed)
    }

    func testObjectToArrayTreatedAsChanged() {
        let result = diff(#"{"a":1}"#, "[1]")
        XCTAssertEqual(result.changes.count, 1)
        XCTAssertEqual(result.changes[0].kind, .changed)
    }

    // MARK: - Counters

    func testCountersMatchChanges() {
        let result = diff(#"{"a":1,"b":2}"#, #"{"b":99,"c":3}"#)
        XCTAssertEqual(result.addedCount, 1)
        XCTAssertEqual(result.removedCount, 1)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes.count, 3)
    }
}
