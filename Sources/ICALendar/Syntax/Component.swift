/// A calendar component (RFC 5545 section 3.6): a `BEGIN`/`END` block holding an
/// ordered mix of properties and nested subcomponents.
///
/// Items are kept in the order they appear so that a parsed calendar
/// serializes back byte-for-byte (after normalization).
public struct ICalComponent: Sendable, Equatable {
    /// One entry in a component's body: either a property or a subcomponent.
    public enum Item: Sendable, Equatable {
        case property(ICalProperty)
        case component(ICalComponent)
    }

    public let name: String
    public var items: [Item]

    public init(name: String, items: [Item] = []) {
        self.name = name
        self.items = items
    }

    // MARK: Convenience accessors

    public var properties: [ICalProperty] {
        items.compactMap {
            if case .property(let p) = $0 { return p }
            return nil
        }
    }

    public var subcomponents: [ICalComponent] {
        items.compactMap {
            if case .component(let c) = $0 { return c }
            return nil
        }
    }

    /// The first property with the given name, if any. Case is ignored.
    public func property(_ name: String) -> ICalProperty? {
        for case .property(let property) in items where ASCII.sameName(property.name, name) { return property }
        return nil
    }

    /// Every property with the given name, in order. Case is ignored.
    public func properties(_ name: String) -> [ICalProperty] {
        properties.filter { ASCII.sameName($0.name, name) }
    }

    /// The first subcomponent with the given name, if any. Case is ignored.
    public func component(_ name: String) -> ICalComponent? {
        for case .component(let component) in items where ASCII.sameName(component.name, name) { return component }
        return nil
    }

    /// Every subcomponent with the given name, in order. Case is ignored.
    public func components(_ name: String) -> [ICalComponent] {
        subcomponents.filter { ASCII.sameName($0.name, name) }
    }

    // MARK: Serialization

    /// The content lines, each ended by a CRLF and none of them folded. See
    /// `ICalProperty.serialized` for what keeps the structure intact.
    public var serialized: String {
        var out: [UInt8] = []
        forEachLine { out += $0 + [0x0D, 0x0A] }
        return String(decoding: out, as: UTF8.self)
    }

    /// Calls `body` with every content line, without its line break.
    func forEachLine(_ body: ([UInt8]) -> Void) {
        var safeName: [UInt8] = []
        ContentText.writeName(name, endedBy: "", to: &safeName)
        body("BEGIN:".utf8 + safeName)
        for item in items {
            switch item {
            case .property(let property):
                var line: [UInt8] = []
                property.write(to: &line)
                body(line)
            case .component(let component):
                component.forEachLine(body)
            }
        }
        body("END:".utf8 + safeName)
    }
}

// MARK: - Parsing

public enum ComponentError: Error, Equatable, Sendable {
    case missingBegin
    case mismatchedEnd(String)
    /// The input ended before the named component's `END` line (strict
    /// parsing only).
    case unexpectedEnd
    /// Components are nested deeper than `ComponentParser.defaultMaxDepth`
    /// (or the caller's limit).
    case nestingTooDeep(limit: Int)
    /// A non-blank content line follows the end of the top-level component
    /// (strict parsing only).
    case trailingContent
    /// A `BEGIN:` line names no component, or (strict parsing only) a
    /// content line has no valid name or no `:` in front of its value.
    case malformedLine(String)
}

public enum ComponentParser {
    /// The default maximum component nesting depth (the top-level component
    /// counts as depth 1). Real calendars nest 3 or 4 levels.
    public static let defaultMaxDepth = 256

    /// Parses a full calendar (a single top-level component) from
    /// unfolded content lines.
    ///
    /// `BEGIN`/`END` are matched case-insensitively and component names are
    /// normalized to upper case. Blank lines are ignored.
    ///
    /// By default parsing is lenient, as in 0.1.0: a line with no `:` or no
    /// name is skipped, control characters are left out, anything after the top-level `END` is ignored, and
    /// components still open when the input stops are closed there. Pass
    /// `strict: true` to throw for those inputs instead.
    ///
    /// - Throws: `ComponentError.missingBegin`, `.mismatchedEnd`,
    ///   `.nestingTooDeep` past `maxDepth`, and `.malformedLine` for a
    ///   `BEGIN:` line with no component name. In strict mode also
    ///   `.unexpectedEnd` if the input stops before the matching `END`,
    ///   `.trailingContent` if anything but blank lines follows it, and
    ///   `.malformedLine` for a non-blank line with no `:`, no valid name, or a
    ///   control character.
    public static func parse(_ lines: [String], maxDepth: Int = defaultMaxDepth,
                             strict: Bool = false) throws -> ICalComponent {
        var i = 0
        while i < lines.count, lines[i].isEmpty { i += 1 }
        guard i < lines.count, let name = value(of: lines[i], afterKeyword: "BEGIN:") else {
            throw ComponentError.missingBegin
        }
        guard !name.isEmpty else { throw ComponentError.malformedLine(lines[i]) }
        i += 1
        let root = try parseBody(name: name, lines: lines, from: &i,
                                 depth: 1, maxDepth: maxDepth, strict: strict)
        while strict, i < lines.count {
            if !lines[i].isEmpty { throw ComponentError.trailingContent }
            i += 1
        }
        return root
    }

    /// The name after `keyword`, in upper case, when `line` starts with it.
    private static func value(of line: String, afterKeyword keyword: String) -> String? {
        guard line.utf8.count >= keyword.utf8.count,
              line.utf8.prefix(keyword.utf8.count).elementsEqual(keyword.utf8, by: { a, b in
                  (a >= 97 && a <= 122 ? a - 32 : a) == b
              }) else { return nil }
        // Some producers leave spaces at the end of a line.
        var name = ContentText.withoutControls(line.utf8.dropFirst(keyword.utf8.count))
        while let last = name.last, last == 0x20 || last == 0x09 { name.removeLast() }
        return ASCII.uppercased(String(decoding: name, as: UTF8.self))
    }

    private static func isStrictlyValid(_ line: String, _ property: ICalProperty) -> Bool {
        ASCII.isName(property.name) && !line.utf8.contains(where: ContentText.isControl)
    }

    private static func parseBody(name: String, lines: [String], from i: inout Int,
                                  depth: Int, maxDepth: Int, strict: Bool) throws -> ICalComponent {
        guard depth <= maxDepth else { throw ComponentError.nestingTooDeep(limit: maxDepth) }
        var items: [ICalComponent.Item] = []
        while i < lines.count {
            let line = lines[i]
            if let subName = value(of: line, afterKeyword: "BEGIN:") {
                guard !subName.isEmpty else { throw ComponentError.malformedLine(line) }
                i += 1
                let sub = try parseBody(name: subName, lines: lines, from: &i,
                                        depth: depth + 1, maxDepth: maxDepth, strict: strict)
                items.append(.component(sub))
            } else if let endName = value(of: line, afterKeyword: "END:") {
                guard endName == name else { throw ComponentError.mismatchedEnd(endName) }
                i += 1
                return ICalComponent(name: name, items: items)
            } else {
                if let p = PropertyParser.parse(line), !strict || isStrictlyValid(line, p) {
                    items.append(.property(p))
                } else if strict, !line.isEmpty {
                    throw ComponentError.malformedLine(line)
                }
                i += 1
            }
        }
        guard !strict else { throw ComponentError.unexpectedEnd }
        return ICalComponent(name: name, items: items)
    }
}
