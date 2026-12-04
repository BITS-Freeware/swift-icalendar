/// A single recurrence occurrence.
///
/// `local` is the wall-clock date-time in the expansion's local space (the
/// DTSTART's wall clock, or the zone's local clock when a zone is supplied).
/// `utc` is the UTC instant, present when the rule is anchored to a time
/// zone. Ordering is by the UTC instant when present, otherwise by the local
/// wall clock.
public struct Occurrence: Sendable, Equatable, Comparable, CustomStringConvertible {
    public let local: ICalDateTime
    public let utc: ICalDateTime?

    public init(local: ICalDateTime, utc: ICalDateTime?) {
        self.local = local
        self.utc = utc
    }

    public var description: String { (utc ?? local).description }

    public static func < (l: Occurrence, r: Occurrence) -> Bool { l.key < r.key }

    private var key: (Int, Int, Int, Int, Int, Int) {
        let d = utc ?? local
        return (d.date.year, d.date.month, d.date.day,
                d.time.hour, d.time.minute, d.time.second)
    }
}

/// Expands a recurrence rule (RFC 5545 3.8.5.3) into occurrences.
///
/// The engine is pure and deterministic: it works in local wall-clock space
/// using only `Gregorian` date math, so results are identical on every
/// platform and run. A `ResolvedZone` may be supplied to anchor a UTC DTSTART
/// to a local wall clock and to skip non-existent local times (DST gaps).
public struct RecurrenceEngine: Sendable {
    public let rule: Recur
    /// The DTSTART wall clock in the expansion's local space.
    public let start: ICalDateTime
    /// The zone, when the rule is anchored to one (UTC DTSTART, or a TZID).
    public let zone: ResolvedZone?
    /// `rule.isExpandable`, computed once rather than on every `next`.
    let isExpandable: Bool

    /// Builds an engine from a rule and a DTSTART.
    ///
    /// - Parameters:
    ///   - rule: the parsed RRULE.
    ///   - dtstart: the DTSTART value.
    ///   - zone: the resolved zone, when the DTSTART carries a TZID (or is
    ///     UTC and a zone is known). `nil` for a floating DTSTART.
    public init(rule: Recur, dtstart: ICalDateTime, zone: ResolvedZone? = nil) {
        self.rule = rule
        self.zone = zone
        self.isExpandable = rule.isExpandable
        if dtstart.kind == .utc, let z = zone {
            // Convert the UTC instant to the zone's local wall clock.
            let local = z.local(fromUTC: foundationDate(dtstart))
            self.start = ICalDateTime(date: local.date, time: local.time, kind: .floating)
        } else {
            self.start = ICalDateTime(date: dtstart.date, time: dtstart.time, kind: .floating)
        }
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

    // MARK: - Core expansion

    /// Generates occurrences one at a time. `state` carries the position.
    /// Returns the next occurrence, or nil when the rule is exhausted.
    func next(state: inout ExpansionState) -> Occurrence? {
        // A rule with out-of-range parts or that can never select a date
        // has no occurrences; stop at once instead of scanning for them.
        guard isExpandable else { return nil }
        // Sub-daily frequencies step within/across days; daily and coarser
        // step by period and expand each period's date set.
        switch rule.freq {
        case .secondly, .minutely, .hourly:
            return nextSubDaily(state: &state)
        case .daily, .weekly, .monthly, .yearly:
            return nextPeriodic(state: &state)
        }
    }

    /// Mutable position for the expansion.
    struct ExpansionState {
        /// Set when expansion stopped at the internal iteration cap rather
        /// than because the rule ended (see `Occurrences.Iterator.gaveUp`).
        var gaveUp = false
        var emitted = 0            // occurrences emitted so far (for COUNT)
        var periodIndex = 0        // which FREQ period we are on
        var periodCursor = 0       // index into the current period's candidates
        var candidates: [ICalDateTime] = []
        // Sub-daily (HOURLY/MINUTELY/SECONDLY) clock state.
        var subY = 0, subM = 0, subD = 0   // current date
        var subH = 0, subMI = 0, subSE = 0 // current clock time
        var subTimeset: [ICalTime] = []    // current day's timeset (after BYSETPOS)
        var subTimesetCursor = 0           // index into subTimeset
        var subFirstDay = true             // apply >= DTSTART filter on first day
        var subStarted = false             // clock initialized from DTSTART
        // Periodic (DAILY/WEEKLY/MONTHLY/YEARLY) wall-clock cursor.
        var pStarted = false               // cursor initialized from DTSTART
        var emptyPeriods = 0               // consecutive periods with no candidate
        var pYear = 0, pMonth = 0, pDay = 0
        var pWeekday = 0
        var pInfo = PeriodicInfo()
    }
}

/// A lazy, chronological sequence of occurrences for a `RecurrenceEngine`.
public struct Occurrences: Sendable, Sequence {
    let engine: RecurrenceEngine
    public func makeIterator() -> Iterator {
        Iterator(engine: engine)
    }
    public struct Iterator: IteratorProtocol {
        let engine: RecurrenceEngine
        var state: RecurrenceEngine.ExpansionState
        init(engine: RecurrenceEngine) {
            self.engine = engine
            self.state = RecurrenceEngine.ExpansionState()
        }
        /// True when the iterator returned `nil` because it hit the internal
        /// iteration cap (a very sparse rule), not because the rule ended.
        /// Check it after the sequence finishes to tell "no more
        /// occurrences" from "gave up searching".
        public var gaveUp: Bool { state.gaveUp }

        public mutating func next() -> Occurrence? {
            engine.next(state: &state)
        }
    }
}
