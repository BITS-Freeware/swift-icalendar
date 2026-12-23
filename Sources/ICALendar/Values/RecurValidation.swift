/// A problem found by `Recur.validate()`.
public enum RecurError: Error, Equatable, Sendable {
    /// INTERVAL is not a positive integer.
    case invalidInterval(String)
    /// A BY* part holds a value that is not an integer, or is outside the
    /// range RFC 5545 allows for it.
    case valueOutOfRange(part: String, value: String)
    /// A BYDAY token is not a weekday with an optional ordinal of 1...53.
    case invalidByDay(String)
    /// The BY* parts can never select a date (for example
    /// `BYMONTH=2;BYMONTHDAY=31`), so the rule has no occurrences.
    case unsatisfiable(String)
    /// A part that RFC 5545 doesn't allow next to the rest of the rule: a
    /// second one of the same name, an UNTIL next to a COUNT, a BYSETPOS with
    /// no other BY* part, or a part that FREQ rules out.
    case notAllowed(part: String)
    /// A part from RFC 7529 that asks for more than this library can do: an
    /// RSCALE other than `GREGORIAN` or a SKIP other than `OMIT`.
    case unsupported(part: String, value: String)
}

extension Recur {
    /// Checks the rule against the rules of RFC 5545 section 3.3.10.
    ///
    /// `Recur.parse` only checks syntax. Call this to reject rules that are
    /// out of range, combine parts that don't go together, or can never
    /// produce an occurrence. `RecurrenceEngine` does not throw: a rule with a
    /// value that is out of range has no occurrences, a non-positive INTERVAL
    /// is treated as 1, and parts that don't go together are all applied.
    ///
    /// - Throws: `RecurError`.
    public func validate() throws {
        if let part = part("INTERVAL") {
            let v = part.values.joined(separator: ",")
            guard let n = Self.number(v), n >= 1 else { throw RecurError.invalidInterval(v) }
        }
        try validateStructure()
        try validateCombination()
    }

    /// The rules of RFC 5545 section 3.3.10 on which parts go together. The
    /// engine doesn't need them: it gives such a rule its evident meaning.
    private func validateCombination() throws {
        var seen: Set<String> = []
        for part in parts where !seen.insert(ASCII.uppercased(part.name)).inserted {
            throw RecurError.notAllowed(part: part.name)
        }
        if seen.contains("COUNT"), seen.contains("UNTIL") { throw RecurError.notAllowed(part: "UNTIL") }
        if seen.contains("BYSETPOS"), !seen.contains(where: { $0.hasPrefix("BY") && $0 != "BYSETPOS" }) {
            throw RecurError.notAllowed(part: "BYSETPOS")
        }
        var excluded = freq == .yearly ? [] : ["BYWEEKNO"]
        if [.daily, .weekly, .monthly].contains(freq) { excluded.append("BYYEARDAY") }
        if freq == .weekly { excluded.append("BYMONTHDAY") }
        for name in excluded where seen.contains(name) { throw RecurError.notAllowed(part: name) }
        let allowsOrdinal = freq == .monthly || (freq == .yearly && !seen.contains("BYWEEKNO"))
        if !allowsOrdinal, let day = byDay.first(where: { $0.ordinal != nil }) {
            throw RecurError.invalidByDay(day.description)
        }
    }

    /// Whether the engine can expand the rule.
    var isExpandable: Bool {
        (try? validateStructure()) != nil
    }

    private func validateStructure() throws {
        // `signed` also allows the negated range (the ranges never include 0).
        // Compared without `abs`, which traps on `Int.min`.
        func check(_ name: String, _ range: ClosedRange<Int>, signed: Bool = false) throws {
            for v in part(name)?.values ?? [] {
                guard let n = Self.number(v) else { throw RecurError.valueOutOfRange(part: name, value: v) }
                let negativeOK = signed && n <= -range.lowerBound && n >= -range.upperBound
                guard range.contains(n) || negativeOK else {
                    throw RecurError.valueOutOfRange(part: name, value: v)
                }
            }
        }
        // Without these checks, a mistake in the part that ends a rule would
        // turn it into a rule without an end.
        for name in ["COUNT", "UNTIL"] {
            guard let part = part(name) else { continue }
            let isValid = part.values.count == 1 && (name == "COUNT" ? count ?? -1 >= 0 : until != nil)
            guard isValid else {
                throw RecurError.valueOutOfRange(part: name, value: part.values.joined(separator: ","))
            }
        }
        for (name, supported) in [("RSCALE", "GREGORIAN"), ("SKIP", "OMIT")] {
            guard let value = part(name)?.values.first, !ASCII.sameName(value, supported) else { continue }
            throw RecurError.unsupported(part: name, value: value)
        }
        try check("BYSECOND", 0...60)
        try check("BYMINUTE", 0...59)
        try check("BYHOUR", 0...23)
        try check("BYMONTH", 1...12)
        try check("BYMONTHDAY", 1...31, signed: true)
        try check("BYYEARDAY", 1...366, signed: true)
        try check("BYWEEKNO", 1...53, signed: true)
        try check("BYSETPOS", 1...366, signed: true)
        for v in part("BYDAY")?.values ?? part("BYWEEKDAY")?.values ?? [] {
            guard Self.parseByDay(v) != nil else { throw RecurError.invalidByDay(v) }
        }
        if let value = part("WKST")?.values.first, Self.weekdayIndex(value) == nil {
            throw RecurError.valueOutOfRange(part: "WKST", value: value)
        }
        try validateSatisfiable()
    }

    /// Detects a BYMONTHDAY that no allowed month can contain, which would
    /// otherwise make the engine scan years for nothing.
    private func validateSatisfiable() throws {
        let days = byMonthDay
        guard !days.isEmpty else { return }
        let months = byMonth.isEmpty ? Array(1...12) : byMonth
        let longest = months.map { m -> Int in
            switch m {
            case 2: return 29
            case 4, 6, 9, 11: return 30
            default: return 31
            }
        }.max() ?? 31
        // A day is reachable when its magnitude fits the longest allowed month.
        guard days.contains(where: { abs($0) <= longest }) else {
            throw RecurError.unsatisfiable("BYMONTHDAY cannot occur in the selected months")
        }
    }
}
