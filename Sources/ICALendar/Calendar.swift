/// A complete iCalendar object: a `VCALENDAR` component (RFC 5545 3.6).
public struct Calendar: Sendable, Equatable {
    public var root: Component

    public init(root: Component) {
        self.root = root
    }

    /// Parses a full iCalendar document (a single `VCALENDAR` block).
    ///
    /// - Parameters:
    ///   - maxDepth: the maximum component nesting depth; deeper input
    ///     throws `ComponentError.nestingTooDeep`.
    ///   - strict: when `false` (the default, as in 0.1.0) lines with no
    ///     `:` are skipped, content after the calendar is ignored and a
    ///     truncated calendar is closed at the end of the input. When
    ///     `true` those inputs throw.
    /// - Throws: `ComponentError` for a missing `BEGIN`, an unbalanced
    ///   `END` or excessive nesting; in strict mode also for a missing
    ///   `END` (truncated input), trailing content (for example a second
    ///   `VCALENDAR`) or a line with no colon.
    ///
    /// One leading byte order mark (U+FEFF), as some producers write, is
    /// ignored.
    public static func parse(_ text: String, maxDepth: Int = ComponentParser.defaultMaxDepth,
                             strict: Bool = false) throws -> Calendar {
        var body = Substring(text)
        if body.unicodeScalars.first == "\u{FEFF}" {
            body = Substring(body.unicodeScalars.dropFirst())
        }
        let lines = Unfold.unfold(String(body))
        let root = try ComponentParser.parse(lines, maxDepth: maxDepth, strict: strict)
        guard root.name == "VCALENDAR" else {
            throw ComponentError.mismatchedEnd(root.name)
        }
        return Calendar(root: root)
    }

    /// Serializes to iCalendar text with CRLF line breaks and 75-octet
    /// folding.
    public var serialized: String {
        let unfolded = root.serialized
        // Split on CRLF, fold each line, rejoin with CRLF.
        let lines = unfolded.components(separatedBy: "\r\n")
        let folded = lines.map { Fold.fold($0) }
        return folded.joined(separator: "\r\n")
    }
}
