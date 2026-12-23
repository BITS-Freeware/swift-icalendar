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

    /// An integer: `[+-]digit+` (RFC 5545 section 3.3.8).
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

    /// A float: `[+-]digit+["."digit+]` (RFC 5545 section 3.3.7).
    public struct Float: Sendable, Equatable, CustomStringConvertible {
        public let value: Double
        public init(_ value: Double) { self.value = value }
        /// The number without an exponent, which iCalendar doesn't have. It
        /// can't write an infinity or a NaN either, and those are `0.0`.
        public var description: String {
            guard value.isFinite else { return "0.0" }
            return Self.plain(String(value))
        }
        public static func parse(_ text: String) -> Float? {
            var bytes = Array(text.utf8)[...]
            if bytes.first == UInt8(ascii: "+") || bytes.first == UInt8(ascii: "-") { bytes.removeFirst() }
            let halves = bytes.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
            guard halves.count <= 2, halves.allSatisfy({ !$0.isEmpty && $0.allSatisfy(ASCII.isDigit) }),
                  let v = Double(text), v.isFinite else { return nil }
            return Float(v)
        }

        /// Writes out the exponent of a number such as `1.5e-07`.
        private static func plain(_ text: String) -> String {
            let halves = text.split(separator: "e")
            guard halves.count == 2, let exponent = Int(halves[1]) else { return text }
            let sign = halves[0].hasPrefix("-") ? "-" : ""
            let digits = halves[0].drop { $0 == "-" }.split(separator: ".")
            let whole = digits[0], fraction = digits.count > 1 && digits[1] != "0" ? digits[1] : ""
            if exponent < 0 {
                return sign + "0." + String(repeating: "0", count: -exponent - whole.count) + whole + fraction
            }
            return sign + whole + fraction + String(repeating: "0", count: max(0, exponent - fraction.count)) + ".0"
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

    /// A URI value (RFC 5545 section 3.3.13).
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
            // Foundation before Swift 6 takes some texts of the wrong length,
            // and a group with one digit.
            guard text.utf8.count % 4 == 0, !text.hasSuffix("===") else { return nil }
            return Data(base64Encoded: text).map { Binary($0) }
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
