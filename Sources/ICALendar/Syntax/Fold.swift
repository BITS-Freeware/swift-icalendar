/// Folds a logical content line into physical lines of at most 75 octets.
///
/// Per RFC 5545 section 3.1, a content line SHOULD NOT be longer than 75
/// octets, excluding the CRLF. Folding inserts a CRLF immediately followed
/// by a single space. A multi-octet UTF-8 character must not be split.
public enum Fold {
    /// Folds `line` into physical lines, each at most `limit` octets. A
    /// limit that is too small for one character is raised to 5 octets.
    public static func fold(_ line: String, limit: Int = 75) -> String {
        guard line.utf8.count > max(limit, 5) else { return line }
        var out: [UInt8] = []
        append(Array(line.utf8), to: &out, limit: limit)
        return String(decoding: out, as: UTF8.self)
    }

    /// Appends the folded `line` to `out`. The work is done on bytes: adding
    /// to a long `String` over and over takes quadratic time.
    static func append(_ line: [UInt8], to out: inout [UInt8], limit: Int = 75) {
        let limit = max(limit, 5)
        var start = 0
        repeat {
            // The space of a continuation line counts too.
            var end = min(start + (start == 0 ? limit : limit - 1), line.count)
            while end < line.count, line[end] & 0xC0 == 0x80 { end -= 1 }
            if start > 0 { out += [0x0D, 0x0A, 0x20] }
            out += line[start..<end]
            start = end
        } while start < line.count
    }
}
