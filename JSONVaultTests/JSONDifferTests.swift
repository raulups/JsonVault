// JSONDifferTests — structural diff between JSONValue trees
import XCTest
@testable import JSONVault

final class JSONDifferTests: XCTestCase {

    // MARK: - Identical values

    func testIdenticalObjectsProduceNoChanges() {
        let json: JSONValue = .object(["key": .string("value")])
        let result = JSONDiffer.diff(json, json)
        XCTAssertTrue(result.changes.isEmpty)
    }

    func testIdenticalArraysProduceNoChanges() {
        let json: JSONValue = .array([.integer(1), .integer(2)])
        let result = JSONDiffer.diff(json, json)
        XCTAssertTrue(result.changes.isEmpty)
    }

    // MARK: - Object diffs

    func testAddedKeyInObject() {
        let lhs: JSONValue = .object(["a": .string("1")])
        let rhs: JSONValue = .object(["a": .string("1"), "b": .string("2")])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.addedCount, 1)
        XCTAssertEqual(result.removedCount, 0)
        XCTAssertEqual(result.changedCount, 0)
        XCTAssertEqual(result.changes[0].path, "$.b")
        XCTAssertEqual(result.changes[0].kind, .added)
        XCTAssertNil(result.changes[0].oldValue)
        XCTAssertEqual(result.changes[0].newValue, .string("2"))
    }

    func testRemovedKeyInObject() {
        let lhs: JSONValue = .object(["a": .string("1"), "b": .string("2")])
        let rhs: JSONValue = .object(["a": .string("1")])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.removedCount, 1)
        XCTAssertEqual(result.changes[0].kind, .removed)
        XCTAssertEqual(result.changes[0].path, "$.b")
        XCTAssertEqual(result.changes[0].oldValue, .string("2"))
        XCTAssertNil(result.changes[0].newValue)
    }

    func testChangedValueInObject() {
        let lhs: JSONValue = .object(["x": .integer(1)])
        let rhs: JSONValue = .object(["x": .integer(2)])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$.x")
        XCTAssertEqual(result.changes[0].oldValue, .integer(1))
        XCTAssertEqual(result.changes[0].newValue, .integer(2))
    }

    func testNestedObjectChange() {
        let lhs: JSONValue = .object(["outer": .object(["inner": .string("old")])])
        let rhs: JSONValue = .object(["outer": .object(["inner": .string("new")])])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$.outer.inner")
    }

    // MARK: - Array diffs

    func testAddedItemInArray() {
        let lhs: JSONValue = .array([.integer(1)])
        let rhs: JSONValue = .array([.integer(1), .integer(2)])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.addedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$[1]")
        XCTAssertEqual(result.changes[0].kind, .added)
    }

    func testRemovedItemInArray() {
        let lhs: JSONValue = .array([.integer(1), .integer(2)])
        let rhs: JSONValue = .array([.integer(1)])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.removedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$[1]")
        XCTAssertEqual(result.changes[0].kind, .removed)
    }

    func testChangedItemInArray() {
        let lhs: JSONValue = .array([.string("a"), .string("b")])
        let rhs: JSONValue = .array([.string("a"), .string("c")])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$[1]")
    }

    // MARK: - Type change (treated as changed at root)

    func testTypeChangeTreatedAsChanged() {
        let lhs: JSONValue = .string("hello")
        let rhs: JSONValue = .integer(42)
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$")
    }

    func testObjectToArrayTreatedAsChanged() {
        let lhs: JSONValue = .object(["a": .integer(1)])
        let rhs: JSONValue = .array([.integer(1)])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.changedCount, 1)
        XCTAssertEqual(result.changes[0].path, "$")
    }

    // MARK: - Counts

    func testCountersMatchChanges() {
        let lhs: JSONValue = .object(["a": .integer(1), "b": .integer(2)])
        let rhs: JSONValue = .object(["b": .integer(99), "c": .integer(3)])
        let result = JSONDiffer.diff(lhs, rhs)
        XCTAssertEqual(result.addedCount, 1)   // c
        XCTAssertEqual(result.removedCount, 1)  // a
        XCTAssertEqual(result.changedCount, 1)  // b
    }
}
