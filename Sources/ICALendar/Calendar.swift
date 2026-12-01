/// A complete iCalendar object: a `VCALENDAR` component (RFC 5545 3.6).
public struct Calendar: Equatable {
    public var root: Component

    public init(root: Component) {
        self.root = root
    }

    /// Parses a full iCalendar document (a single `VCALENDAR` block).
    public static func parse(_ text: String) throws -> Calendar {
        let lines = Unfold.unfold(text)
        let root = try ComponentParser.parse(lines)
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
