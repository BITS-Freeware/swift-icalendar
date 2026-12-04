/// A complete iCalendar object: a `VCALENDAR` component (RFC 5545 3.6).
public struct Calendar: Sendable, Equatable {
    public var root: Component

    public init(root: Component) {
        self.root = root
    }

    /// Parses a full iCalendar document (a single `VCALENDAR` block).
    ///
    /// - Parameter maxDepth: the maximum component nesting depth; deeper
    ///   input throws `ComponentError.nestingTooDeep`.
    /// - Throws: `ComponentError` for a missing `END` (truncated input),
    ///   trailing content (for example a second `VCALENDAR`), malformed
    ///   lines or excessive nesting.
    public static func parse(_ text: String, maxDepth: Int = ComponentParser.defaultMaxDepth) throws -> Calendar {
        let lines = Unfold.unfold(text)
        let root = try ComponentParser.parse(lines, maxDepth: maxDepth)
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
