// CleanResult — output of JSONCleaner, carries both success and failure states
import Foundation

struct CleanResult {
    /// Whether the input was successfully parsed as JSON after cleaning.
    let ok: Bool
    /// The cleaned (and pretty-printed when ok) JSON string.
    let cleaned: String
    /// The parsed JSON value (nil when ok is false).
    let value: Any?
    /// Human-readable labels for each transformation applied; shown as badges in the UI.
    let transforms: [String]
    /// Localized error description when ok is false.
    let error: String?
}
