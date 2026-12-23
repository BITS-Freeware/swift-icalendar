/// A single iCalendar property: `NAME [";" PARAM]* ":" VALUE`.
///
/// Parameters may carry a value (`NAME=VALUE`) or be bare (`NAME`). A
/// parameter value may be quoted or unquoted and may be multi-valued
/// (`NAME=V1,V2`).
public struct ICalProperty: Sendable, Equatable {
    public struct Parameter: Sendable, Equatable, CustomStringConvertible {
        public let name: String
        /// The parameter value(s). Empty when the parameter is bare. They are
        /// plain text: the quotes and the escapes of RFC 6868 (`^n`, `^'`,
        /// and `^^`) are only in the calendar.
        public let values: [String]

        public init(name: String, values: [String]) {
            self.name = name
            self.values = values
        }

        /// The parameter as it is written. A quote, a line break, and a `^`
        /// are escaped as RFC 6868 says; other control characters, which
        /// can't be in a calendar, are left out.
        public var description: String {
            var out: [UInt8] = []
            write(to: &out)
            return String(decoding: out, as: UTF8.self)
        }

        func write(to out: inout [UInt8]) {
            ContentText.writeName(name, endedBy: "\":;=", to: &out)
            for (index, value) in values.enumerated() {
                out.append(UInt8(ascii: index == 0 ? "=" : ","))
                ContentText.writeParameterValue(value, to: &out)
            }
        }
    }

    public let name: String
    public var parameters: [Parameter]
    /// The value as it is written in the calendar, so a TEXT value is still
    /// escaped here: see `text`.
    public let value: String

    public init(name: String, parameters: [Parameter] = [], value: String) {
        self.name = name
        self.parameters = parameters
        self.value = value
    }

    /// Serializes the property to a single logical content line.
    ///
    /// No name, parameter, or value can add a line or change the structure
    /// of the calendar: a character that would end a name becomes a `-`, a
    /// line break in the value becomes `\n`, other control characters are
    /// left out, and a property called `BEGIN` or `END` gets `X-` in front.
    public var serialized: String {
        var out: [UInt8] = []
        write(to: &out)
        return String(decoding: out, as: UTF8.self)
    }

    func write(to out: inout [UInt8]) {
        if ASCII.sameName(name, "BEGIN") || ASCII.sameName(name, "END") { out += "X-".utf8 }
        ContentText.writeName(name, to: &out)
        for parameter in parameters {
            out.append(UInt8(ascii: ";"))
            parameter.write(to: &out)
        }
        out.append(UInt8(ascii: ":"))
        ContentText.writeValue(value, to: &out)
    }
}

/// Writes the parts of a content line so that none can end the line or be
/// taken for another part.
enum ContentText {
    /// Writes a name. What would end it, which a parsed name never has,
    /// becomes a `-`; other characters that RFC 5545 doesn't allow, such as
    /// the `_` that some producers use, are kept.
    static func writeName(_ name: String, endedBy ends: String = "\":;", to out: inout [UInt8]) {
        if name.isEmpty { out.append(UInt8(ascii: "-")) }
        for byte in name.utf8 {
            out.append(isControl(byte) || ends.utf8.contains(byte) ? UInt8(ascii: "-") : byte)
        }
    }

    static func writeValue(_ value: String, to out: inout [UInt8]) {
        var afterCR = false
        for byte in value.utf8 {
            defer { afterCR = byte == 0x0D }
            if byte == 0x0A && afterCR { continue }
            if byte == 0x0A || byte == 0x0D {
                out += "\\n".utf8
            } else if !isControl(byte) {
                out.append(byte)
            }
        }
    }

    static func writeParameterValue(_ value: String, to out: inout [UInt8]) {
        let isQuoted = value.isEmpty || value.utf8.contains { ",;:".utf8.contains($0) }
        if isQuoted { out.append(UInt8(ascii: "\"")) }
        var afterCR = false
        for byte in value.utf8 {
            defer { afterCR = byte == 0x0D }
            switch byte {
            case 0x0A where afterCR: break
            case 0x0A, 0x0D: out += "^n".utf8
            case UInt8(ascii: "\""): out += "^'".utf8
            case UInt8(ascii: "^"): out += "^^".utf8
            default: if !isControl(byte) { out.append(byte) }
            }
        }
        if isQuoted { out.append(UInt8(ascii: "\"")) }
    }

    /// Undoes the escapes of RFC 6868. A `^` in front of anything else is
    /// kept, as that RFC says.
    static func decodeParameterValue(_ bytes: [UInt8]) -> String {
        guard bytes.contains(UInt8(ascii: "^")) else { return String(decoding: bytes, as: UTF8.self) }
        var out: [UInt8] = []
        var index = 0
        while index < bytes.count {
            var length = 2
            switch (bytes[index], index + 1 < bytes.count ? bytes[index + 1] : 0) {
            case (UInt8(ascii: "^"), UInt8(ascii: "n")): out.append(0x0A)
            case (UInt8(ascii: "^"), UInt8(ascii: "'")): out.append(UInt8(ascii: "\""))
            case (UInt8(ascii: "^"), UInt8(ascii: "^")): out.append(UInt8(ascii: "^"))
            case (let byte, _): out.append(byte); length = 1
            }
            index += length
        }
        return String(decoding: out, as: UTF8.self)
    }

    static func withoutControls(_ bytes: some Collection<UInt8>) -> [UInt8] {
        bytes.contains(where: isControl) ? bytes.filter { !isControl($0) } : Array(bytes)
    }

    /// A control character that can't be in a content line (all but HTAB).
    static func isControl(_ byte: UInt8) -> Bool { (byte < 0x20 && byte != 0x09) || byte == 0x7F }
}

/// Parses a single logical content line into a `ICalProperty`.
public enum PropertyParser {
    /// Parses `line` into a property. Returns nil if the line has no value
    /// colon (a colon outside quoted parameter values) or no name, if a name
    /// has a quote in it, or for `BEGIN` and `END`.
    ///
    /// Control characters, which a calendar can't have, are left out.
    ///
    /// Property names are case-insensitive (RFC 5545 section 2) and are
    /// turned into upper case.
    public static func parse(_ line: String) -> ICalProperty? {
        let bytes = ContentText.withoutControls(line.utf8)
        var isQuoted = false
        let colon = bytes.firstIndex { byte in
            if byte == UInt8(ascii: "\"") { isQuoted.toggle() }
            return byte == UInt8(ascii: ":") && !isQuoted
        }
        guard let colon else { return nil }
        let head = bytes[..<colon]
        let nameEnd = head.firstIndex(of: UInt8(ascii: ";")) ?? colon
        let name = ASCII.uppercased(String(decoding: head[..<nameEnd], as: UTF8.self))
        // `BEGIN` and `END` with parameters are neither a component nor a
        // property.
        guard isName(head[..<nameEnd]), !["", "BEGIN", "END"].contains(name),
              let parameters = parameters(head[nameEnd...]) else { return nil }
        return ICalProperty(name: name, parameters: parameters,
                        value: String(decoding: bytes[(colon + 1)...], as: UTF8.self))
    }

    /// Whether what is in the place of a name can be kept as one.
    private static func isName(_ bytes: ArraySlice<UInt8>) -> Bool {
        !bytes.contains(UInt8(ascii: "\""))
    }

    /// The parameters in `bytes`, which is empty or begins with a `;`. `nil`
    /// if one has a name that can't be kept.
    private static func parameters(_ bytes: ArraySlice<UInt8>) -> [ICalProperty.Parameter]? {
        var result: [ICalProperty.Parameter] = []
        var index = bytes.startIndex
        while index < bytes.endIndex {
            index += 1 // the `;`
            let nameEnd = bytes[index...].firstIndex { $0 == UInt8(ascii: "=") || $0 == UInt8(ascii: ";") }
                ?? bytes.endIndex
            guard isName(bytes[index..<nameEnd]) else { return nil }
            let name = String(decoding: bytes[index..<nameEnd], as: UTF8.self)
            index = nameEnd
            var values: [String] = []
            if index < bytes.endIndex, bytes[index] == UInt8(ascii: "=") {
                index += 1
                var value: [UInt8] = []
                var isQuoted = false
                // A quoted value may contain `;`, `,`, and `:`.
                while index < bytes.endIndex, isQuoted || bytes[index] != UInt8(ascii: ";") {
                    switch bytes[index] {
                    case UInt8(ascii: "\""): isQuoted.toggle()
                    case UInt8(ascii: ",") where !isQuoted:
                        values.append(ContentText.decodeParameterValue(value))
                        value = []
                    case let byte: value.append(byte)
                    }
                    index += 1
                }
                values.append(ContentText.decodeParameterValue(value))
            }
            // A stray `;` is no parameter.
            if !name.isEmpty { result.append(ICalProperty.Parameter(name: name, values: values)) }
        }
        return result
    }
}
