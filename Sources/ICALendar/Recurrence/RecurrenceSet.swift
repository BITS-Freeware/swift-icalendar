// A recurrence set: the RRULE expansion (RecurrenceEngine) layered with the
// RDATE, EXDATE, and RECURRENCE-ID properties (RFC 5545 sections 3.8.4.4 and 3.8.5).
//
// The final occurrence set is:
//   (engine ∪ RDATE) − EXDATE, then for each RECURRENCE-ID override (id, new)
//   remove the instance at `id` and add the instance at `new`.
//
// All RDATE/EXDATE/override values are normalized to the expansion's local
// wall-clock space (the same space the engine works in), so they compare
// exactly against the engine's `Occurrence.local` values.

/// A RECURRENCE-ID override: the original instance (`id`) is replaced by the
/// instance at `dtstart`. Both are in the expansion's local wall-clock space.
public struct RecurrenceOverride: Sendable, Equatable {
    public let id: ICalDateTime
    public let dtstart: ICalDateTime

    public init(id: ICalDateTime, dtstart: ICalDateTime) {
        self.id = id
        self.dtstart = dtstart
    }
}

/// The full set of occurrences for a recurring (or single) calendar instance:
/// the RRULE expansion plus RDATE additions, EXDATE exclusions, and
/// RECURRENCE-ID overrides. Exposes a lazy chronological sequence and a range
/// query, mirroring `RecurrenceEngine`.
public struct RecurrenceSet: Sendable {
    /// The base DTSTART, as given (UTC or floating).
    public let dtstart: ICalDateTime
    /// The RRULE, when present. `nil` means a single instance.
    public let rule: Recur?
    /// The resolved zone, when the instance is anchored to one.
    public let zone: ResolvedZone?
    /// RDATE values, normalized to local space and sorted.
    public let rdates: [ICalDateTime]
    /// EXDATE values, normalized to local space.
    public let exdates: Set<ICalDateTime>
    /// RECURRENCE-ID overrides, normalized to local space.
    public let overrides: [RecurrenceOverride]

    /// Builds a recurrence set.
    ///
    /// - Parameters:
    ///   - dtstart: the base DTSTART (UTC or floating).
    ///   - rule: the parsed RRULE, or `nil` for a single instance.
    ///   - zone: the resolved zone, when the DTSTART carries a TZID (or is
    ///     UTC and a zone is known). `nil` for a floating DTSTART.
    ///   - rdates: RDATE values (UTC or floating).
    ///   - exdates: EXDATE values (UTC or floating).
    ///   - overrides: RECURRENCE-ID overrides (each `id`/`dtstart` UTC or
    ///     floating).
    public init(dtstart: ICalDateTime,
                rule: Recur? = nil,
                zone: ResolvedZone? = nil,
                rdates: [ICalDateTime] = [],
                exdates: [ICalDateTime] = [],
                overrides: [RecurrenceOverride] = []) {
        let zone = zone ?? (dtstart.kind == .utc ? .utc : nil)
        self.dtstart = dtstart
        self.rule = rule
        self.zone = zone
        // A date that is there twice is one occurrence.
        self.rdates = Set(rdates.map { normalizeLocal($0, zone: zone) }).sorted()
        self.exdates = Set(exdates.map { normalizeLocal($0, zone: zone) })
        self.overrides = overrides.map {
            RecurrenceOverride(id: normalizeLocal($0.id, zone: zone),
                                dtstart: normalizeLocal($0.dtstart, zone: zone))
        }
    }

    /// All occurrences, as a lazy sequence in chronological order.
    public var occurrences: SetOccurrences {
        SetOccurrences(set: self)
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

    // MARK: - Internals

    /// The single base DTSTART occurrence (no rule).
    func makeBaseOccurrence() -> Occurrence {
        makeOccurrence(normalizeLocal(dtstart, zone: zone))
    }

    /// Builds an occurrence from a local wall-clock date-time.
    func makeOccurrence(_ local: ICalDateTime) -> Occurrence {
        RecurrenceEngine.occurrence(local, zone: zone)
    }
}

/// Converts a value to the expansion's local wall-clock space: a UTC value is
/// converted through the zone when one is supplied; a floating value is used
/// as written, but for a leap second, which counts as the second before (RFC
/// 5545 section 3.3.12).
func normalizeLocal(_ value: ICalDateTime, zone: ResolvedZone?) -> ICalDateTime {
    if value.kind == .utc, let zone { return zone.local(utcSeconds: value.wallSeconds) }
    let time = value.time
    return ICalDateTime(date: value.date, time: ICalTime(hour: time.hour, minute: time.minute,
                                                         second: min(time.second, 59)), kind: .floating)
}

/// A lazy, chronological sequence of occurrences for a `RecurrenceSet`.
public struct SetOccurrences: Sequence, Sendable {
    let set: RecurrenceSet
    public func makeIterator() -> SetOccurrences.Iterator {
        SetOccurrences.Iterator(set: set)
    }

    public struct Iterator: IteratorProtocol {
        let set: RecurrenceSet
        let exdates: Set<ICalDateTime>
        let overrideIds: Set<ICalDateTime>
        let overrideNews: [ICalDateTime]
        /// The RRULE expansion; nil for a single instance (`single`).
        var engineIter: Occurrences.Iterator?
        var single: Occurrence?
        var rdateIdx: Int
        var overrideNewIdx: Int
        var engineNext: Occurrence?
        var rdateNext: ICalDateTime?
        var overrideNext: ICalDateTime?

        init(set: RecurrenceSet) {
            self.set = set
            self.exdates = set.exdates
            self.overrideIds = Set(set.overrides.map { $0.id })
            self.overrideNews = Set(set.overrides.map { $0.dtstart }).sorted()
            self.rdateIdx = 0
            self.overrideNewIdx = 0
            // The base expansion as a lazy iterator.
            if let rule = set.rule {
                let engine = RecurrenceEngine(rule: rule, dtstart: set.dtstart, zone: set.zone)
                self.engineIter = engine.occurrences.makeIterator()
                self.single = nil
            } else {
                self.engineIter = nil
                self.single = set.makeBaseOccurrence()
            }
            self.engineNext = self.advanceEngine()
            self.rdateNext = self.advanceRdate()
            self.overrideNext = self.advanceOverride()
        }

        /// True when the RRULE expansion stopped at its internal iteration
        /// cap (see `Occurrences.Iterator.gaveUp`), so later instances of a
        /// very sparse rule may be missing.
        public var gaveUp: Bool { engineIter?.gaveUp ?? false }

        public mutating func next() -> Occurrence? {
            // Pick the smallest local wall clock among the three candidates.
            var best: ICalDateTime?
            if let e = engineNext { best = e.local }
            if let r = rdateNext, best == nil || r < best! { best = r }
            if let o = overrideNext, best == nil || o < best! { best = o }
            guard let local = best else { return nil }

            // Advance every stream whose current candidate equals `local`, so
            // a coincident instance (e.g. an RDATE matching an RRULE
            // occurrence) is emitted once.
            if engineNext?.local == local { engineNext = advanceEngine() }
            if rdateNext == local { rdateNext = advanceRdate() }
            if overrideNext == local { overrideNext = advanceOverride() }
            return set.makeOccurrence(local)
        }

        /// The next engine occurrence not excluded by EXDATE or an override id.
        private mutating func advanceEngine() -> Occurrence? {
            while let occ = nextFromEngine() {
                if !exdates.contains(occ.local) && !overrideIds.contains(occ.local) {
                    return occ
                }
            }
            return nil
        }

        private mutating func nextFromEngine() -> Occurrence? {
            if engineIter != nil { return engineIter?.next() }
            defer { single = nil }
            return single
        }

        /// The next RDATE not excluded by EXDATE or an override id.
        private mutating func advanceRdate() -> ICalDateTime? {
            while rdateIdx < set.rdates.count {
                let d = set.rdates[rdateIdx]
                rdateIdx += 1
                if !exdates.contains(d) && !overrideIds.contains(d) { return d }
            }
            return nil
        }

        /// The next override new-time (overrides always win over EXDATE).
        private mutating func advanceOverride() -> ICalDateTime? {
            guard overrideNewIdx < overrideNews.count else { return nil }
            let d = overrideNews[overrideNewIdx]
            overrideNewIdx += 1
            return d
        }
    }
}
