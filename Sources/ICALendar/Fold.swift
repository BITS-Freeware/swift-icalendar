/// Folds a logical content line into physical lines of at most 75 octets.
///
/// Per RFC 5545 section 3.1, a content line SHOULD NOT be longer than 75
/// octets, excluding the CRLF. Folding inserts a CRLF immediately followed
/// by a single space. A multi-octet UTF-8 character must not be split.
public enum Fold {
    /// Folds `line` into physical lines, each at most `limit` octets.
    public static func fold(_ line: String, limit: Int = 75) -> String {
        var physical: [String] = []
        var current = ""
        var currentOctets = 0
        for scalar in line.unicodeScalars {
            let octets = utf8Length(of: scalar)
            if currentOctets + octets > limit && !current.isEmpty {
                physical.append(current)
                current = " "
                currentOctets = 1
            }
            current.unicodeScalars.append(scalar)
            currentOctets += octets
        }
        physical.append(current)
        return physical.joined(separator: "\r\n")
    }

    /// The number of UTF-8 octets a single scalar encodes to.
    static func utf8Length(of scalar: Unicode.Scalar) -> Int {
        switch scalar.value {
        case 0x0000...0x007F: return 1
        case 0x0080...0x07FF: return 2
        case 0x0800...0xFFFF: return 3
        default: return 4
        }
    }
}
