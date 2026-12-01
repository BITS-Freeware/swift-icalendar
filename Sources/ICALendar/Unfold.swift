/// Unfolds a block of iCalendar text into logical content lines.
///
/// Per RFC 5545 section 3.1, a long content line may be split into a
/// multiple-line representation by inserting a CRLF immediately followed by
/// a single linear white-space character (space or tab). Unfolding removes
/// that CRLF-plus-white-space pair.
public enum Unfold {
    /// Returns the logical content lines, without line breaks.
    ///
    /// Accepts CRLF, LF, or CR as line breaks. A physical line that begins
    /// with a space or tab is a continuation of the previous line.
    public static func unfold(_ input: String) -> [String] {
        var physical: [String] = []
        var current = ""
        var pendingCR = false
        for scalar in input.unicodeScalars {
            switch scalar {
            case "\r":
                pendingCR = true
            case "\n":
                physical.append(current)
                current = ""
                pendingCR = false
            default:
                if pendingCR {
                    // A lone CR is a line break.
                    physical.append(current)
                    current = ""
                    pendingCR = false
                }
                current.unicodeScalars.append(scalar)
            }
        }
        if pendingCR || !current.isEmpty {
            physical.append(current)
        }

        var logical: [String] = []
        for line in physical {
            if let first = line.unicodeScalars.first,
               first == " " || first == "\t",
               !logical.isEmpty {
                var rest = line
                rest.unicodeScalars.removeFirst()
                logical[logical.count - 1] += String(rest.unicodeScalars)
            } else {
                logical.append(line)
            }
        }
        return logical
    }
}
