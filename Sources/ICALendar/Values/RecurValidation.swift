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
}

extension Recur {
    /// Checks the rule against the RFC 5545 3.3.10 ranges.
    ///
    /// `Recur.parse` only checks syntax. Call this to reject rules that are
    /// out of range or can never produce an occurrence. `RecurrenceEngine`
    /// does not throw: for a rule that fails any check except INTERVAL it
    /// yields no occurrences, and a non-positive INTERVAL is treated as 1.
    ///
    /// - Throws: `RecurError`.
    public func validate() throws {
        if let v = part("INTERVAL")?.values.first {
            guard let n = Int(v), n >= 1 else { throw RecurError.invalidInterval(v) }
        }
        try validateStructure()
    }

    /// Whether the rule passes every check except INTERVAL.
    var isExpandable: Bool {
        (try? validateStructure()) != nil
    }

    private func validateStructure() throws {
        // `signed` also allows the negated range (the ranges never include 0).
        // Compared without `abs`, which traps on `Int.min`.
        func check(_ name: String, _ range: ClosedRange<Int>, signed: Bool = false) throws {
            for v in part(name)?.values ?? [] {
                guard let n = Int(v) else { throw RecurError.valueOutOfRange(part: name, value: v) }
                let negativeOK = signed && n <= -range.lowerBound && n >= -range.upperBound
                guard range.contains(n) || negativeOK else {
                    throw RecurError.valueOutOfRange(part: name, value: v)
                }
            }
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
