/// A single recurrence occurrence.
///
/// `local` is the wall-clock date-time in the expansion's local space (the
/// DTSTART's wall clock, or the zone's local clock when a zone is supplied).
/// `utc` is the UTC instant, present when DTSTART is in UTC or a zone is
/// supplied. Ordering is by the UTC instant when present, otherwise by the local
/// wall clock.
public struct Occurrence: Sendable, Equatable, Comparable, CustomStringConvertible {
    public let local: ICalDateTime
    public let utc: ICalDateTime?

    public init(local: ICalDateTime, utc: ICalDateTime?) {
        self.local = local
        self.utc = utc
    }

    public var description: String { (utc ?? local).description }

    public static func < (l: Occurrence, r: Occurrence) -> Bool {
        (l.utc ?? l.local) < (r.utc ?? r.local)
    }

}

/// Expands a recurrence rule (RFC 5545 section 3.8.5.3) into occurrences.
///
/// The engine is pure and deterministic: it works in local wall-clock space
/// using only `Gregorian` date math, so results are identical on every
/// platform and run. A `ResolvedZone` may be supplied to anchor a UTC DTSTART
/// to a local wall clock and to skip non-existent local times (DST gaps).
///
/// A rule that `Recur.validate()` finds out of range, and a DTSTART that is
/// not a valid date and time, have no occurrences.
public struct RecurrenceEngine: Sendable {
    public let rule: Recur
    /// The DTSTART wall clock in the expansion's local space.
    public let start: ICalDateTime
    /// The zone, when the rule is anchored to one (a TZID, or a UTC DTSTART).
    public let zone: ResolvedZone?
    /// The rule, read once. `nil` if it can't be expanded.
    let resolved: ResolvedRule?

    /// Builds an engine from a rule and a DTSTART.
    ///
    /// - Parameters:
    ///   - rule: the parsed RRULE.
    ///   - dtstart: the DTSTART value.
    ///   - zone: the resolved zone, when the DTSTART carries a TZID (or is
    ///     UTC and a zone is known). `nil` for a floating DTSTART, and for a
    ///     UTC one that recurs in UTC.
    public init(rule: Recur, dtstart: ICalDateTime, zone: ResolvedZone? = nil) {
        let zone = zone ?? (dtstart.kind == .utc ? .utc : nil)
        let start = normalizeLocal(dtstart, zone: zone)
        self.rule = rule
        self.zone = zone
        self.start = start
        resolved = rule.isExpandable && dtstart.isValid
            ? ResolvedRule(rule, start: start, until: rule.until.map { normalizeLocal($0, zone: zone) }) : nil
    }

    /// All occurrences, as a lazy sequence in chronological order.
    public var occurrences: Occurrences {
        Occurrences(engine: self)
    }

    /// Occurrences whose instant falls in `[from, through]` (inclusive).
    /// `from`/`through` are local wall-clock date-times in the expansion's
    /// local space (compare against `Occurrence.local`).
    public func occurrences(from: ICalDateTime, through: ICalDateTime) -> [Occurrence] {
        var out: [Occurrence] = []
        for occ in occurrences {
            let l = occ.local
            if l < from { continue }
            if l > through { break }
            out.append(occ)
        }
        return out
    }

    // MARK: - Limits

    /// The last year the engine expands into (iCalendar years have 4 digits).
    static var maxYear: Int { 9999 }

    /// An interval, in units of `freq`, that spans more than 10,000 years.
    static func maxInterval(_ freq: Recur.Freq) -> Int {
        let days = 10_000 * 366
        switch freq {
        case .yearly: return 10_000
        case .monthly: return 120_000
        case .weekly: return days / 7 + 1
        case .daily: return days
        case .hourly: return days * 24
        case .minutely: return days * 24 * 60
        case .secondly: return days * 24 * 3600
        }
    }

    /// Builds an occurrence from a local wall-clock date-time.
    static func occurrence(_ local: ICalDateTime, zone: ResolvedZone?) -> Occurrence {
        Occurrence(local: local, utc: zone.map { ICalDateTime(wallSeconds: $0.utcSeconds(local), kind: .utc) })
    }
}

/// A lazy, chronological sequence of occurrences for a `RecurrenceEngine`.
public struct Occurrences: Sendable, Sequence {
    let engine: RecurrenceEngine
    public func makeIterator() -> Iterator {
        Iterator(engine: engine)
    }
    public struct Iterator: IteratorProtocol {
        private let zone: ResolvedZone?
        private var expansion: RuleExpansion?
        /// Occurrences returned so far, for COUNT.
        private var returned = 0

        init(engine: RecurrenceEngine) {
            zone = engine.zone
            expansion = engine.resolved.map { RuleExpansion(rule: $0, start: engine.start) }
        }

        /// True when the iterator returned `nil` because it hit the internal
        /// iteration cap (a very sparse rule), not because the rule ended.
        /// Check it after the sequence finishes to tell "no more
        /// occurrences" from "gave up searching".
        public var gaveUp: Bool { expansion?.gaveUp ?? false }

        public mutating func next() -> Occurrence? {
            guard expansion != nil else { return nil }
            if let count = expansion?.rule.count, returned >= count { return nil }
            while let local = expansion?.next() {
                // RFC 5545 section 3.3.10: a nonexistent local time (inside a
                // DST gap) is ignored and does not count toward COUNT.
                if let zone, !zone.existsLocal(local) { continue }
                returned += 1
                return RecurrenceEngine.occurrence(local, zone: zone)
            }
            return nil
        }
    }
}
