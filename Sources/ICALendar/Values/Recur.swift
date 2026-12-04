/// A recurrence rule value (RFC 5545 3.8.5.3): `FREQ=...;PART=...`.
///
/// This type parses and serializes the RRULE value. Recurrence expansion
/// (producing the actual dates) is a separate concern (M5).
public struct Recur: Sendable, Equatable, CustomStringConvertible {
    public enum Freq: String, Equatable, CaseIterable, Sendable {
        case secondly = "SECONDLY"
        case minutely = "MINUTELY"
        case hourly = "HOURLY"
        case daily = "DAILY"
        case weekly = "WEEKLY"
        case monthly = "MONTHLY"
        case yearly = "YEARLY"
    }

    /// A single rule part and its (possibly multi-valued) value.
    public struct Part: Equatable, CustomStringConvertible, Sendable {
        public let name: String
        public let values: [String]
        public var description: String {
            name + "=" + values.joined(separator: ",")
        }
        public init(name: String, values: [String]) {
            self.name = name
            self.values = values
        }
    }

    public let freq: Freq
    /// All parts in order, including FREQ.
    public var parts: [Part]

    public init(freq: Freq, parts: [Part]) {
        self.freq = freq
        self.parts = parts
    }

    public var description: String {
        parts.map { $0.description }.joined(separator: ";")
    }

    /// Parses an RRULE value. Returns nil for invalid input.
    public static func parse(_ text: String) -> Recur? {
        var parts: [Part] = []
        var freq: Freq?
        for chunk in text.split(separator: ";") {
            let c = String(chunk)
            guard let eq = c.firstIndex(of: "=") else { return nil }
            let name = String(c[..<eq])
            let value = String(c[c.index(after: eq)...])
            let values = value.isEmpty ? [] : value.split(separator: ",").map(String.init)
            if name == "FREQ" {
                guard let f = Freq(rawValue: values.first ?? "") else { return nil }
                freq = f
            }
            parts.append(Part(name: name, values: values))
        }
        guard let f = freq else { return nil }
        return Recur(freq: f, parts: parts)
    }
}
