/// A complete iCalendar object: a `VCALENDAR` component (RFC 5545 section 3.6).
public struct ICalCalendar: Sendable, Equatable {
    public var root: ICalComponent

    public init(root: ICalComponent) {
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
                             strict: Bool = false) throws -> ICalCalendar {
        try parse(utf8: text.utf8, maxDepth: maxDepth, strict: strict)
    }

    /// Parses the bytes of an iCalendar file, which are UTF-8.
    ///
    /// Prefer this to decoding the file first: some producers fold a line in
    /// the middle of a character, and only the bytes can be put together
    /// again (see `Unfold.unfold(utf8:)`). Otherwise the same as
    /// `parse(_:maxDepth:strict:)`.
    public static func parse(utf8 bytes: some Sequence<UInt8>, maxDepth: Int = ComponentParser.defaultMaxDepth,
                             strict: Bool = false) throws -> ICalCalendar {
        var lines = Unfold.unfold(utf8: bytes)
        if let first = lines.first, first.unicodeScalars.first == "\u{FEFF}" {
            lines[0] = String(first.unicodeScalars.dropFirst())
        }
        let root = try ComponentParser.parse(lines, maxDepth: maxDepth, strict: strict)
        guard root.name == "VCALENDAR" else {
            throw ComponentError.mismatchedEnd(root.name)
        }
        return ICalCalendar(root: root)
    }

    /// Serializes to iCalendar text with CRLF line breaks and 75-octet
    /// folding.
    public var serialized: String {
        var out: [UInt8] = []
        root.forEachLine { line in
            Fold.append(line, to: &out)
            out += [0x0D, 0x0A]
        }
        return String(decoding: out, as: UTF8.self)
    }
}
