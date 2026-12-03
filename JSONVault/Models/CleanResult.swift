// Output of JSONCleaner: formatted JSON, parsed value, applied transforms and error (if any).

import Foundation

struct CleanResult: Sendable {
    let ok: Bool
    /// Pretty-printed JSON when `ok`; otherwise the fragment that failed (for display).
    let cleaned: String
    let value: JSONValue?
    let transforms: [String]
    let error: String?
}
