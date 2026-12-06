import Foundation

/// Simple scalar value types (RFC 5545 3.3).
///
/// These are thin wrappers that validate on parse and serialize back to
/// their canonical form.
public enum ICalValue {
    // MARK: BOOLEAN

    /// A boolean: `TRUE` or `FALSE` (RFC 5545 3.3.2).
    public struct Boolean: Sendable, Equatable, CustomStringConvertible {
        public let value: Bool
        public init(_ value: Bool) { self.value = value }
        public var description: String { value ? "TRUE" : "FALSE" }
        public static func parse(_ text: String) -> Boolean? {
            switch text.uppercased() {
            case "TRUE": return Boolean(true)
            case "FALSE": return Boolean(false)
            default: return nil
            }
        }
    }

    // MARK: INTEGER

    /// An integer: `[+-]digit+` (RFC 5545 3.3.9).
    public struct Integer: Sendable, Equatable, CustomStringConvertible {
        public let value: Int
        public init(_ value: Int) { self.value = value }
        public var description: String { String(value) }
        public static func parse(_ text: String) -> Integer? {
            Int(text)
                .map { Integer($0) }
        }
    }

    // MARK: FLOAT

    /// A float: `[+-]digit+["."digit+]` (RFC 5545 3.3.10).
    public struct Float: Sendable, Equatable, CustomStringConvertible {
        public let value: Double
        public init(_ value: Double) { self.value = value }
        public var description: String { String(value) }
        public static func parse(_ text: String) -> Float? {
            guard let v = Double(text) else { return nil }
            // Reject non-finite values.
            guard v.isFinite else { return nil }
            return Float(v)
        }
    }

    // MARK: TEXT

    /// A text value (RFC 5545 3.3.11). Stored escaped; use `TextEscape`
    /// to convert to/from raw text.
    public struct Text: Sendable, Equatable, CustomStringConvertible {
        public let value: String
        public init(_ value: String) { self.value = value }
        public var description: String { value }
        public static func parse(_ text: String) -> Text { Text(text) }
    }

    // MARK: URI

    /// A URI value (RFC 5545 3.3.12).
    public struct URI: Sendable, Equatable, CustomStringConvertible {
        public let value: String
        public init(_ value: String) { self.value = value }
        public var description: String { value }
        public static func parse(_ text: String) -> URI { URI(text) }
    }

    // MARK: BINARY

    /// A binary value, base64-encoded (RFC 5545 3.3.1).
    public struct Binary: Sendable, Equatable, CustomStringConvertible {
        public let data: Data
        public init(_ data: Data) { self.data = data }
        public var description: String { data.base64EncodedString() }
        /// Parses base64. Returns nil for invalid base64.
        public static func parse(_ text: String) -> Binary? {
            Data(base64Encoded: text)
                .map { Binary($0) }
        }
    }

    // MARK: CAL-ADDRESS

    /// A cal-address value: a URI that identifies a calendar user
    /// (RFC 5545 3.3.3).
    public struct CalAddress: Sendable, Equatable, CustomStringConvertible {
        public let value: String
        public init(_ value: String) { self.value = value }
        public var description: String { value }
        public static func parse(_ text: String) -> CalAddress { CalAddress(text) }
    }
}
