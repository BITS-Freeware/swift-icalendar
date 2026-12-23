/// Escaping and unescaping of TEXT property values.
///
/// Per RFC 5545 section 3.3.11, the following characters in a TEXT value
/// MUST be preceded by a backslash: backslash, semicolon, comma, and the
/// newline sequence (escaped as the two characters `\n`).
public enum TextEscape {
    private static let backslash = UInt8(ascii: "\\")

    /// Escapes a raw text value for use in a TEXT property. A line break of
    /// any kind (LF, CR, or CRLF) becomes `\n`.
    public static func escape(_ text: String) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(text.utf8.count)
        var afterCR = false
        for byte in text.utf8 {
            defer { afterCR = byte == 0x0D }
            switch byte {
            case backslash, UInt8(ascii: ";"), UInt8(ascii: ","): out += [backslash, byte]
            case 0x0A where afterCR: break
            case 0x0A, 0x0D: out += [backslash, UInt8(ascii: "n")]
            default: out.append(byte)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Unescapes a TEXT property value back to raw text. Both `\n` and `\N`
    /// are a newline. A backslash in front of any other character is kept.
    public static func unescape(_ text: String) -> String {
        guard text.utf8.contains(backslash) else { return text }
        var out: [UInt8] = []
        out.reserveCapacity(text.utf8.count)
        var isEscaped = false
        for byte in text.utf8 {
            guard isEscaped else {
                if byte == backslash { isEscaped = true } else { out.append(byte) }
                continue
            }
            isEscaped = false
            switch byte {
            case backslash, UInt8(ascii: ";"), UInt8(ascii: ","): out.append(byte)
            case UInt8(ascii: "n"), UInt8(ascii: "N"): out.append(0x0A)
            default: out += [backslash, byte]
            }
        }
        if isEscaped { out.append(backslash) }
        return String(decoding: out, as: UTF8.self)
    }

    /// Splits a value at each `separator` (a comma or a semicolon) that has
    /// no backslash in front. The parts are still escaped.
    static func split(_ text: String, at separator: Unicode.Scalar) -> [String] {
        var parts: [String] = []
        var start = text.utf8.startIndex
        var isEscaped = false
        for index in text.utf8.indices {
            let byte = text.utf8[index]
            if isEscaped {
                isEscaped = false
            } else if byte == backslash {
                isEscaped = true
            } else if byte == UInt8(ascii: separator) {
                parts.append(String(decoding: text.utf8[start..<index], as: UTF8.self))
                start = text.utf8.index(after: index)
            }
        }
        parts.append(String(decoding: text.utf8[start...], as: UTF8.self))
        return parts
    }
}
