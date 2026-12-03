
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

    // MARK: - 14. Firebase HTTP response with malformed wrapper

    
    func testFirebaseHTTPResponseExtraction() {
        let raw = "HTTP response: [403 Forbidden: {\"error\":{\"code\":403,\"message\":\"Permission denied\"}}]"
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"Permission denied\""),
                      "Inner JSON object not extracted. Got: \(result.cleaned)")
        XCTAssertTrue(result.transforms.contains("extracted_json"))
    }

    // MARK: - 15. Already clean JSON applies zero transforms

    func testAlreadyCleanJSONHasNoTransforms() {
        let raw = #"{"hello":"world"}"#
        let result = clean(raw)
        XCTAssertTrue(result.ok)
        XCTAssertTrue(result.transforms.isEmpty,
                      "Expected no transforms for clean JSON, got: \(result.transforms)")
        assertValidJSON(result.cleaned)
    }

    // MARK: - 16. JSON buried deep inside arbitrary noise

    func testJSONBuriedInArbitraryNoise() {
        let raw = """
        === diagnostic dump ===
        node-1234 ready
        payload follows ↓↓↓
        {"id":42,"events":["a","b","c"]}
        end of dump
        """
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"events\""))
        XCTAssertTrue(result.transforms.contains("extracted_json"))
    }

    // MARK: - 17. No JSON anywhere → explicit error

    func testNoJSONAnywhereReturnsError() {
        let result = clean("just some logs, nothing to extract here at all")
        XCTAssertFalse(result.ok)
        XCTAssertNotNil(result.error)
    }

    // MARK: - 18. Longest valid candidate wins

    
    func testLongestCandidateWins() {
        let raw = #"prefix {"a":1} middle {"outer":{"inner":true,"nums":[1,2,3]}} tail"#
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        assertValidJSON(result.cleaned)
        XCTAssertTrue(result.cleaned.contains("\"outer\""),
                      "Expected outer object, got: \(result.cleaned)")
    }

    // MARK: - 19+. Fidelity (the cleaner must never alter data)

    func testIntegerOneIsNotTurnedIntoBoolean() {
        let result = clean(#"{"count":1,"zero":0,"flag":true}"#)
        XCTAssertEqual(result.value?["count"], .number("1"))
        XCTAssertEqual(result.value?["zero"], .number("0"))
        XCTAssertEqual(result.value?["flag"], .bool(true))
    }

    func testNumberLiteralsArePreserved() {
        let result = clean(#"{"price":1234.50,"big":12345678901234567890,"exp":1e-7}"#)
        XCTAssertTrue(result.cleaned.contains("1234.50"), result.cleaned)
        XCTAssertTrue(result.cleaned.contains("12345678901234567890"), result.cleaned)
        XCTAssertTrue(result.cleaned.contains("1e-7"), result.cleaned)
    }

    func testKeyOrderIsPreserved() {
        let result = clean(#"{"zeta":1,"alpha":2,"mid":3}"#)
        let z = result.cleaned.range(of: "zeta")
        let a = result.cleaned.range(of: "alpha")
        let m = result.cleaned.range(of: "mid")
        XCTAssertNotNil(z); XCTAssertNotNil(a); XCTAssertNotNil(m)
        if let z, let a, let m {
            XCTAssertTrue(z.lowerBound < a.lowerBound && a.lowerBound < m.lowerBound, result.cleaned)
        }
    }

    func testSlashesAreNotEscaped() {
        let result = clean(#"{"url":"https://example.com/a/b"}"#)
        XCTAssertTrue(result.cleaned.contains("https://example.com/a/b"), result.cleaned)
    }

    func testSmartQuotesInsideValidStringsAreKept() {
        let result = clean("{\"q\":\"He said \u{201C}hi\u{201D}\"}")
        XCTAssertTrue(result.ok)
        XCTAssertTrue(result.transforms.isEmpty, "\(result.transforms)")
        XCTAssertEqual(result.value?["q"], .string("He said \u{201C}hi\u{201D}"))
    }

    func testTrailingCommaRepairDoesNotTouchStrings() {
        let result = clean(#"{"s":"a, }","b":1,}"#)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertEqual(result.value?["s"], .string("a, }"))
        XCTAssertTrue(result.transforms.contains("removed_trailing_commas"))
    }

    // MARK: - Never return a silent fragment

    func testTruncatedJSONIsAnErrorNotAFragment() {
        let result = clean(#"Response: {"user":{"id":1,"name":"Ann"},"items":[1,2,3"#)
        XCTAssertFalse(result.ok, "Got fragment: \(result.cleaned)")
        XCTAssertNotNil(result.error)
    }

    func testBrokenJSONIsAnErrorNotAFragment() {
        let result = clean(#"{"meta":{"v":1},"msg":"he said "hi" loudly","extra":{"k":2}}"#)
        XCTAssertFalse(result.ok, "Got fragment: \(result.cleaned)")
        XCTAssertNotNil(result.error)
    }

    // MARK: - Escaped / stringified payloads

    func testEscapedJSONInLogLine() {
        let result = clean(#"D/Api: body={\"a\":\"b\",\"n\":2}"#)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertEqual(result.value?["a"], .string("b"))
        XCTAssertTrue(result.transforms.contains("unescaped_json"), "\(result.transforms)")
    }

    func testStringifiedJSONIsUnwrapped() {
        let result = clean(#""{\"a\":1}""#)
        XCTAssertTrue(result.ok)
        XCTAssertEqual(result.value?["a"], .number("1"))
        XCTAssertTrue(result.transforms.contains("unwrapped_string"))
    }

    // MARK: - Logcat variants

    func testInterleavedLogcatLinesFromOtherTagsAreIgnored() {
        let raw = """
        2026-05-26 10:22:56.521  4020-4073  okhttp.OkHttpClient  com.example.app  I  {"a":"foo","b":{"cod
        2026-05-26 10:22:56.522  4020-4099  Choreographer        com.example.app  I  Skipped 30 frames!
        2026-05-26 10:22:56.523  4020-4073  okhttp.OkHttpClient  com.example.app  I  e":"BAR"}}
        """
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertEqual(result.value?["b"]?["code"], .string("BAR"))
    }

    func testAdbThreadtimeFormat() {
        let raw = """
        05-26 10:22:56.521  4020  4073 I okhttp.OkHttpClient: {"status":"ok",
        05-26 10:22:56.522  4020  4073 I okhttp.OkHttpClient: "items":[1,2]}
        """
        let result = clean(raw)
        XCTAssertTrue(result.ok, "error: \(result.error ?? "none")")
        XCTAssertTrue(result.transforms.contains("stripped_logcat"))
        XCTAssertEqual(result.value?["items"], .array([.number("1"), .number("2")]))
    }
}
