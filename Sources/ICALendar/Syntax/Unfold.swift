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
        unfold(utf8: input.utf8)
    }

    /// Returns the logical content lines of UTF-8 text.
    ///
    /// Use this for the bytes of a file. RFC 5545 warns that some producers
    /// fold in the middle of a character; its bytes are together again only
    /// after unfolding, so decoding such a file first would damage it.
    /// Bytes that aren't UTF-8 become U+FFFD.
    public static func unfold(utf8 input: some Sequence<UInt8>) -> [String] {
        var lines: [String] = []
        var current: [UInt8] = []
        // After a line break, the next byte says if the line goes on.
        var atBreak = false
        var afterCR = false
        for byte in input {
            defer { afterCR = byte == 0x0D }
            if byte == 0x0A, afterCR { continue }
            if atBreak {
                atBreak = false
                if byte == 0x20 || byte == 0x09 { continue }
                lines.append(String(decoding: current, as: UTF8.self))
                current.removeAll(keepingCapacity: true)
            }
            if byte == 0x0D || byte == 0x0A {
                atBreak = true
            } else {
                current.append(byte)
            }
        }
        if atBreak || !current.isEmpty { lines.append(String(decoding: current, as: UTF8.self)) }
        return lines
    }
}
