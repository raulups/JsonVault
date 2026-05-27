// JSONCleanerTests — regression suite for JSONCleaner (13 cases, logcat split-key is headline)
import XCTest
@testable import JSONVault

final class JSONCleanerTests: XCTestCase {

    // MARK: - Helpers

    private func clean(_ raw: String) -> CleanResult {
        JSONCleaner.clean(raw)
    }

    private func assertValidJSON(
        _ string: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        guard let data = string.data(using: .utf8) else {
            XCTFail("Not UTF-8 encodable", file: file, line: line)
            return
        }
        XCTAssertNoThrow(
            try JSONSerialization.jsonObject(with: data),
            "Expected valid JSON, got: \(string)",
            file: file,
            line: line
        )
    }

    // MARK: - 1. Logcat split-key (headline test)

    func testLogcatSplitKey() {
        // okhttp chunks a JSON key mid-sequence across two log lines.
        // "cod" + "e" must reassemble into "code".
        let raw = """
           {"a":"foo","b":{"cod
           2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient     com.example.app  I  e":"BAR"}}
           """
        let result = clean(raw)
        XCTAssertTrue(result.ok, "Expected ok=true, error: \(result.error ?? "none")")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"code\""),
                      "'code' key not reassembled. Got: \(result.cleaned)")
        XCTAssertTrue(result.cleaned.contains("\"BAR\""),
                      "Value BAR missing. Got: \(result.cleaned)")
        XCTAssertTrue(result.transforms.contains("stripped_logcat"))
    }

    // MARK: - 2. Plain JSON passthrough

    func testPlainJSONPassthrough() {
        let json = #"{"hello":"world","count":42}"#
        let result = clean(json)
        XCTAssertTrue(result.ok)
        assertValidJSON(result.cleaned)
        XCTAssertFalse(result.transforms.contains("stripped_logcat"))
        XCTAssertFalse(result.transforms.contains("stripped_ios_console"))
    }

    // MARK: - 3. Single-line logcat

    func testLogcatSingleLine() {
        let raw = "2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient  com.example.app  I  {\"status\":200,\"ok\":true}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_logcat"))
        assertValidJSON(result.cleaned)
    }

    // MARK: - 4. iOS Console timestamp stripping

    func testIOSConsoleTimestamp() {
        let raw = "2026-05-26 10:22:56.521 MyApp[1234:5678] {\"event\":\"tap\",\"x\":10}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_ios_console"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 5. Docker ISO timestamp stripping

    func testDockerTimestamp() {
        let raw = "2026-05-26T10:22:56.521Z {\"level\":\"info\",\"msg\":\"started\"}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_docker"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 6. Leading DEBUG: prefix

    func testLeadingDebugPrefix() {
        let raw = "DEBUG: {\"key\":\"value\"}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_log_level"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 7. Smart quotes repair

    func testSmartQuotesRepair() {
        // U+201C / U+201D smart quotes instead of ASCII "
        let raw = "{\u{201C}hello\u{201D}:\u{201C}world\u{201D}}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("fixed_smart_quotes"))
        assertValidJSON(result.cleaned)
    }

    // MARK: - 8. Trailing comma repair

    func testTrailingCommaRepair() {
        let raw = "{\"a\":1,\"b\":2,}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("removed_trailing_commas"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 9. JSON embedded in surrounding text

    func testJSONEmbeddedInText() {
        let raw = "Response body: {\"id\":99,\"name\":\"test\"} (200 OK)"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("extracted_json"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"id\""))
    }

    // MARK: - 10. Invalid input returns error

    func testInvalidJSONReturnsError() {
        let result = clean("this is not json at all")
        XCTAssertFalse(result.ok)
        XCTAssertNotNil(result.error)
    }

    // MARK: - 11. JSON array passthrough

    func testJSONArrayPassthrough() {
        let raw = "[1,2,3,{\"a\":\"b\"}]"
        let result = clean(raw)
        XCTAssertTrue(result.ok)
        assertValidJSON(result.cleaned)
    }

    // MARK: - 12. [WARN] bracketed log-level prefix

    func testBracketedWarnPrefix() {
        let raw = "[WARN] {\"warning\":\"high latency\",\"ms\":2500}"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_log_level"),
                      "transforms: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 13. Multi-line logcat with JSON split across lines

    func testLogcatMultipleLines() {
        let raw = """
        2026-05-26 10:22:56.521  4020-4073  OkHttpClient  com.example.app  I  {"items":[1,
        2026-05-26 10:22:56.522  4020-4073  OkHttpClient  com.example.app  I  2,3],"total":3}
        """
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"total\""))
    }
}
