// JSONValue — Codable wrapper for arbitrary JSON values used in Entry storage
import Foundation

indirect enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case integer(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    // MARK: Codable

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
            return
        }
        if let v = try? c.decode(Bool.self)   { self = .bool(v);    return }
        if let v = try? c.decode(Int.self)    { self = .integer(v); return }
        if let v = try? c.decode(Double.self) { self = .double(v);  return }
        if let v = try? c.decode(String.self) { self = .string(v);  return }
        if let v = try? c.decode([JSONValue].self)         { self = .array(v);  return }
        if let v = try? c.decode([String: JSONValue].self) { self = .object(v); return }
        throw DecodingError.dataCorruptedError(
            in: c, debugDescription: "Cannot decode JSONValue"
        )
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null:           try c.encodeNil()
        case .bool(let v):    try c.encode(v)
        case .integer(let v): try c.encode(v)
        case .double(let v):  try c.encode(v)
        case .string(let v):  try c.encode(v)
        case .array(let v):   try c.encode(v)
        case .object(let v):  try c.encode(v)
        }
    }

    // MARK: Conversion from Any

    /// Convert from `JSONSerialization.jsonObject` output.
    static func from(any value: Any) -> JSONValue {
        switch value {
        case is NSNull:               return .null
        case let b as Bool:           return .bool(b)
        case let n as Int:            return .integer(n)
        case let n as Double:         return .double(n)
        case let s as String:         return .string(s)
        case let a as [Any]:          return .array(a.map { from(any: $0) })
        case let d as [String: Any]:  return .object(d.mapValues { from(any: $0) })
        default:                      return .null
        }
    }
}
