/// A calendar component (RFC 5545 3.6): a `BEGIN`/`END` block holding an
/// ordered mix of properties and nested subcomponents.
///
/// Items are kept in the order they appear so that a parsed calendar
/// serializes back byte-for-byte (after normalization).
public struct Component: Equatable {
    /// One entry in a component's body: either a property or a subcomponent.
    public enum Item: Equatable {
        case property(Property)
        case component(Component)
    }

    public let name: String
    public var items: [Item]

    public init(name: String, items: [Item] = []) {
        self.name = name
        self.items = items
    }

    // MARK: Convenience accessors

    public var properties: [Property] {
        items.compactMap {
            if case .property(let p) = $0 { return p }
            return nil
        }
    }

    public var subcomponents: [Component] {
        items.compactMap {
            if case .component(let c) = $0 { return c }
            return nil
        }
    }

    /// The first property with the given name, if any.
    public func property(_ name: String) -> Property? {
        properties.first { $0.name == name }
    }

    /// The first subcomponent with the given name, if any.
    public func component(_ name: String) -> Component? {
        subcomponents.first { $0.name == name }
    }

    // MARK: Serialization

    public var serialized: String {
        var out = "BEGIN:\(name)\r\n"
        for item in items {
            switch item {
            case .property(let p): out += p.serialized + "\r\n"
            case .component(let c): out += c.serialized
            }
        }
        out += "END:\(name)\r\n"
        return out
    }
}

// MARK: - Parsing

public enum ComponentError: Error, Equatable {
    case missingBegin
    case mismatchedEnd(String)
    case unexpectedEnd
}

public enum ComponentParser {
    /// Parses a full calendar (a single top-level component) from
    /// unfolded content lines.
    public static func parse(_ lines: [String]) throws -> Component {
        var i = 0
        guard i < lines.count, lines[i].hasPrefix("BEGIN:") else {
            throw ComponentError.missingBegin
        }
        let name = String(lines[i].dropFirst(6))
        i += 1
        return try parseBody(name: name, lines: lines, from: &i)
    }

    private static func parseBody(name: String, lines: [String], from i: inout Int) throws -> Component {
        var items: [Component.Item] = []
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("BEGIN:") {
                let subName = String(line.dropFirst(6))
                i += 1
                let sub = try parseBody(name: subName, lines: lines, from: &i)
                items.append(.component(sub))
            } else if line.hasPrefix("END:") {
                let endName = String(line.dropFirst(4))
                guard endName == name else { throw ComponentError.mismatchedEnd(endName) }
                i += 1
                break
            } else {
                if let p = PropertyParser.parse(line) {
                    items.append(.property(p))
                }
                i += 1
            }
        }
        return Component(name: name, items: items)
    }
}
