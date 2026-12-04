/// Escaping and unescaping of TEXT property values.
///
/// Per RFC 5545 section 3.3.11, the following characters in a TEXT value
/// MUST be preceded by a backslash: backslash, semicolon, comma, and the
/// newline sequence (escaped as the two characters `\n`).
public enum TextEscape {
    /// Escapes a raw text value for use in a TEXT property.
    public static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            switch ch {
            case "\\": out += "\\\\"
            case ";": out += "\\;"
            case ",": out += "\\,"
            case "\n": out += "\\n"
            case "\r": out += "\\n"
            // CRLF is a single Character, so it needs its own case.
            case "\r\n": out += "\\n"
            default: out.append(ch)
            }
        }
        return out
    }

    /// Unescapes a TEXT property value back to raw text.
    public static func unescape(_ text: String) -> String {
        var out = ""
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == "\\" {
                let next = text.index(after: i)
                if next < text.endIndex {
                    switch text[next] {
                    case "\\": out.append("\\")
                    case ";": out.append(";")
                    case ",": out.append(",")
                    case "n": out.append("\n")
                    default:
                        // Unknown escape: keep both characters verbatim.
                        out.append(c)
                        out.append(text[next])
                    }
                    i = text.index(after: next)
                    continue
                }
            }
            out.append(c)
            i = text.index(after: i)
        }
        return out
    }
}
