/// A single iCalendar property: `NAME [";" PARAM]* ":" VALUE`.
///
/// Parameters may carry a value (`NAME=VALUE`) or be bare (`NAME`). A
/// parameter value may be quoted or unquoted and may be multi-valued
/// (`NAME=V1,V2`).
public struct Property: Sendable, Equatable {
    public struct Parameter: Sendable, Equatable, CustomStringConvertible {
        public let name: String
        /// The parameter value(s). Empty when the parameter is bare.
        public let values: [String]

        public var description: String {
            if values.isEmpty { return name }
            return name + "=" + values.map { Self.quoteIfNeeded($0) }.joined(separator: ",")
        }

        /// Quotes a value when it contains characters that require quoting.
        static func quoteIfNeeded(_ v: String) -> String {
            let needsQuote = v.isEmpty
                || v.contains(where: { $0 == "\"" || $0 == "," || $0 == ";" || $0 == ":" })
            return needsQuote ? "\"" + v + "\"" : v
        }
    }

    public let name: String
    public var parameters: [Parameter]
    public let value: String

    public init(name: String, parameters: [Parameter] = [], value: String) {
        self.name = name
        self.parameters = parameters
        self.value = value
    }

    /// Serializes the property to a single logical content line.
    public var serialized: String {
        var s = name
        for p in parameters { s += ";" + p.description }
        s += ":" + value
        return s
    }
}

/// Parses a single logical content line into a `Property`.
public enum PropertyParser {
    /// Parses `line` into a property. Returns nil if the line has no value
    /// colon (a colon outside quoted parameter values).
    public static func parse(_ line: String) -> Property? {
        guard let colonIndex = findValueColon(line) else { return nil }
        let head = Array(line[..<colonIndex].unicodeScalars)
        let value = String(line[line.index(after: colonIndex)...])

        // Property name: up to the first ';'.
        var i = 0
        while i < head.count && head[i] != ";" { i += 1 }
        // Property names are case-insensitive (RFC 5545 3.1); normalize.
        let name = String(String.UnicodeScalarView(head[0..<i])).uppercased()

        var parameters: [Property.Parameter] = []
        while i < head.count {
            // head[i] == ';'
            i += 1
            let pStart = i
            while i < head.count && head[i] != "=" && head[i] != ";" { i += 1 }
            let pName = String(String.UnicodeScalarView(head[pStart..<i]))
            if i < head.count && head[i] == "=" {
                i += 1
                var vals: [String] = []
                var val: [Unicode.Scalar] = []
                var inQuotes = false
                // A quoted value may contain ';' (and ',' and ':').
                while i < head.count && (inQuotes || head[i] != ";") {
                    let vc = head[i]
                    if vc == "\"" {
                        inQuotes.toggle()
                    } else if vc == "," && !inQuotes {
                        vals.append(String(String.UnicodeScalarView(val)))
                        val = []
                    } else {
                        val.append(vc)
                    }
                    i += 1
                }
                vals.append(String(String.UnicodeScalarView(val)))
                parameters.append(Property.Parameter(name: pName, values: vals))
            } else {
                parameters.append(Property.Parameter(name: pName, values: []))
            }
        }
        return Property(name: name, parameters: parameters, value: value)
    }

    /// Finds the index of the colon that introduces the value, skipping
    /// colons inside quoted parameter values.
    private static func findValueColon(_ line: String) -> String.Index? {
        var inQuotes = false
        var i = line.startIndex
        while i < line.endIndex {
            let c = line[i]
            if c == "\"" { inQuotes.toggle() }
            else if c == ":" && !inQuotes { return i }
            i = line.index(after: i)
        }
        return nil
    }
}
