/// A single recurrence occurrence.
///
/// `local` is the wall-clock date-time in the expansion's local space (the
/// DTSTART's wall clock, or the zone's local clock when a zone is supplied).
/// `utc` is the UTC instant, present when the rule is anchored to a time
/// zone. Ordering is by the UTC instant when present, otherwise by the local
/// wall clock.
public struct Occurrence: Equatable, Comparable, CustomStringConvertible {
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
public struct RecurrenceEngine {
    public let rule: Recur
    /// The DTSTART wall clock in the expansion's local space.
    public let start: ICalDateTime
    /// The zone, when the rule is anchored to one (UTC DTSTART, or a TZID).
    public let zone: ResolvedZone?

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
        var emitted = 0            // occurrences emitted so far (for COUNT)
        var periodIndex = 0        // which FREQ period we are on
        var periodCursor = 0       // index into the current period's candidates
        var candidates: [ICalDateTime] = []
        var subOffset = 0          // sub-daily: seconds stepped from DTSTART
    }

    // MARK: Daily and coarser

    private func nextPeriodic(state: inout ExpansionState) -> Occurrence? {
        while true {
            // COUNT: stop once we have emitted enough occurrences.
            if let count = rule.count, state.emitted >= count {
                return nil
            }
            // Load the current period's candidate date-times if needed.
            if state.periodCursor >= state.candidates.count {
                let loadedIndex = state.periodIndex
                guard let cands = periodCandidates(index: loadedIndex) else {
                    return nil // no more periods (UNTIL reached)
                }
                // Apply BYSETPOS to the period's candidate set, ranking the
                // FULL set (RFC 5545 3.8.5.3: BYSETPOS selects from the set
                // the other BY* parts produce, before DTSTART anchoring).
                var setPos = applySetPos(cands)
                // First period: drop occurrences before DTSTART (RFC 5545:
                // the first instance is DTSTART). Applied after BYSETPOS so
                // the set is ranked in full.
                if loadedIndex == 0 {
                    setPos = setPos.filter { $0.date >= start.date }
                }
                state.candidates = setPos
                state.periodCursor = 0
                state.periodIndex += 1
            }
            while state.periodCursor < state.candidates.count {
                let dt = state.candidates[state.periodCursor]
                state.periodCursor += 1
                // Skip non-existent local times (DST gaps).
                if let z = zone, !z.existsLocal(dt) { continue }
                // UNTIL: stop once we pass it (compare in the same space).
                if let until = rule.until, dt > untilLocal(until) {
                    return nil
                }
                let occ = makeOccurrence(dt)
                state.emitted += 1
                return occ
            }
            // Period exhausted; advance to the next period.
            state.periodCursor = 0
            state.candidates = []
        }
    }

    /// The candidate date-times for the FREQ period at `index`, after applying
    /// every date-level BY* part (BYMONTH, BYWEEKNO, BYYEARDAY, BYMONTHDAY,
    /// BYDAY) and the sub-daily time expansion (BYHOUR/BYMINUTE/BYSECOND).
    /// Returns nil when the period sequence has ended (UNTIL).
    private func periodCandidates(index: Int) -> [ICalDateTime]? {
        let r = rule
        var dates: [ICalDate]
        switch r.freq {
        case .daily:
            dates = dailyDates(period: index)
        case .weekly:
            dates = weeklyDates(period: index)
        case .monthly:
            dates = monthlyDates(period: index)
        case .yearly:
            dates = yearlyDates(period: index)
        default:
            return []
        }
        // Apply date-level BY* filters (AND).
        dates = filterDates(dates, index: index)
        // Expand each date into its time set.
        var out: [ICalDateTime] = []
        for d in dates {
            for t in timesForDay() {
                out.append(ICalDateTime(date: d, time: t, kind: .floating))
            }
        }
        return out
    }

    /// Date candidates for a DAILY period (before BY* filtering).
    private func dailyDates(period: Int) -> [ICalDate] {
        let step = r_interval()
        let d = Gregorian.addDays(year: start.date.year, month: start.date.month,
                                   day: start.date.day, days: period * step)
        return [d]
    }

    /// Date candidates for a WEEKLY period (before BY* filtering).
    ///
    /// The week starts on WKST. When BYDAY is present it selects the
    /// weekdays within the week (limiting); otherwise the single day of the
    /// week matching the DTSTART's weekday is used.
    private func weeklyDates(period: Int) -> [ICalDate] {
        let step = r_interval()
        let wkst = rule.wkst
        // The WKST-anchored week start for this period.
        let base = Gregorian.addDays(year: start.date.year, month: start.date.month,
                                     day: start.date.day, days: period * 7 * step)
        let weekStart = Gregorian.weekStart(year: base.year, month: base.month,
                                            day: base.day, weekStart: wkst)
        let byDay = rule.byDay
        if byDay.isEmpty {
            // No BYDAY: the single day of the week matching DTSTART's weekday.
            let startDow = Gregorian.dayOfWeek(year: start.date.year,
                                               month: start.date.month, day: start.date.day)
            let offset = (startDow - wkst + 7) % 7
            return [Gregorian.addDays(year: weekStart.year, month: weekStart.month,
                                      day: weekStart.day, days: offset)]
        }
        // BYDAY limits the weekdays within the week.
        var out: [ICalDate] = []
        for bd in byDay {
            // Ordinal BYDAY within a week is unusual; treat ordinal as the
            // weekday itself (weeks have at most one of each weekday).
            let target = bd.weekday
            let offset = (target - wkst + 7) % 7
            let d = Gregorian.addDays(year: weekStart.year, month: weekStart.month,
                                      day: weekStart.day, days: offset)
            out.append(d)
        }
        return out
    }

    /// Date candidates for a MONTHLY period (before BY* filtering).
    ///
    /// The month is the DTSTART's month advanced by `period * interval`.
    /// BYMONTHDAY / BYDAY (with ordinal) / BYDAY (without) select the days.
    private func monthlyDates(period: Int) -> [ICalDate] {
        let step = r_interval()
        let monthsAhead = period * step
        let (y, m) = addMonths(start.date.year, start.date.month, monthsAhead)
        let byMonthDay = rule.byMonthDay
        let byDay = rule.byDay
        // BYMONTHDAY selects specific days of the month.
        if !byMonthDay.isEmpty {
            var out: [ICalDate] = []
            for md in byMonthDay {
                if let d = resolveMonthDay(y, m, md) {
                    out.append(d)
                }
            }
            return out
        }
        // BYDAY with an ordinal: the nth (or nth-from-last) weekday of the month.
        if !byDay.isEmpty, byDay.contains(where: { $0.ordinal != nil }) {
            var out: [ICalDate] = []
            for bd in byDay {
                if let o = bd.ordinal, let d = ordinalWeekdayInMonth(y, m, o, bd.weekday) {
                    out.append(d)
                }
            }
            return out
        }
        // BYDAY without ordinal: every occurrence of those weekdays in the month.
        if !byDay.isEmpty {
            var out: [ICalDate] = []
            let dim = Gregorian.daysInMonth(year: y, month: m)
            for day in 1...dim {
                let dow = Gregorian.dayOfWeek(year: y, month: m, day: day)
                if byDay.contains(where: { $0.weekday == dow }) {
                    out.append(ICalDate(year: y, month: m, day: day))
                }
            }
            return out
        }
        // No BYMONTHDAY / BYDAY: the DTSTART's day of month, clamped.
        return [clampDay(y, m, start.date.day)]
    }

    /// Date candidates for a YEARLY period (before BY* filtering).
    private func yearlyDates(period: Int) -> [ICalDate] {
        let step = r_interval()
        let year = start.date.year + period * step
        let byYearDay = rule.byYearDay
        let byMonthDay = rule.byMonthDay
        let byDay = rule.byDay
        // BYYEARDAY selects specific days of the year.
        if !byYearDay.isEmpty {
            var out: [ICalDate] = []
            for yd in byYearDay {
                if let d = resolveYearDay(year, yd) { out.append(d) }
            }
            return out
        }
        // BYMONTHDAY selects specific days of each (BYMONTH-restricted) month.
        if !byMonthDay.isEmpty {
            var out: [ICalDate] = []
            for m in monthsInYear(year) {
                for md in byMonthDay {
                    if let d = resolveMonthDay(year, m, md) { out.append(d) }
                }
            }
            return out
        }
        // BYDAY with ordinal: the nth (or nth-from-last) weekday of the YEAR
        // (RFC 5545 3.8.5.3: an ordinal BYDAY is year-relative unless the
        // frequency is MONTHLY). Example 24: BYDAY=20MO is the 20th Monday
        // of the year. A BYMONTH part is applied later as a filter.
        if !byDay.isEmpty, byDay.contains(where: { $0.ordinal != nil }) {
            var out: [ICalDate] = []
            for bd in byDay {
                if let o = bd.ordinal, let d = ordinalWeekdayInYear(year, o, bd.weekday) {
                    out.append(d)
                }
            }
            return out
        }
        // BYDAY without ordinal: every occurrence of those weekdays in the year.
        if !byDay.isEmpty {
            var out: [ICalDate] = []
            for m in monthsInYear(year) {
                let dim = Gregorian.daysInMonth(year: year, month: m)
                for day in 1...dim {
                    let dow = Gregorian.dayOfWeek(year: year, month: m, day: day)
                    if byDay.contains(where: { $0.weekday == dow }) {
                        out.append(ICalDate(year: year, month: m, day: day))
                    }
                }
            }
            return out
        }
        // No BY* date part selecting days: the DTSTART's day of month,
        // clamped, applied to each BYMONTH month (or the DTSTART's month when
        // BYMONTH is absent). In the first period, dates before DTSTART are
        // skipped (RFC 5545: the first instance is DTSTART).
        if rule.byMonth.isEmpty {
            return [clampDay(year, start.date.month, start.date.day)]
        }
        var out: [ICalDate] = []
        for m in rule.byMonth.sorted() {
            out.append(clampDay(year, m, start.date.day))
        }
        return out
    }

    // MARK: BY* date filters (AND)

    /// The date-level BY* parts that *generated* the candidate set for this
    /// frequency and period index. They are not re-applied as filters; every
    /// other date-level BY* part is ANDed on top (RFC 5545 3.8.5.3: when
    /// several date-selecting parts are present, the result is the
    /// intersection).
    private func generatingParts(index: Int) -> Set<ByPart> {
        let r = rule
        switch r.freq {
        case .daily:
            return []
        case .weekly:
            if !r.byDay.isEmpty { return [.byDay] }
            return []
        case .monthly:
            if !r.byMonthDay.isEmpty { return [.byMonthDay] }
            if !r.byDay.isEmpty { return [.byDay] }
            return []
        case .yearly:
            if !r.byYearDay.isEmpty { return [.byYearDay] }
            if !r.byMonthDay.isEmpty { return [.byMonthDay] }
            if !r.byDay.isEmpty { return [.byDay] }
            return []
        default:
            return []
        }
    }

    private enum ByPart { case byYearDay, byMonthDay, byDay }

    /// Applies the date-level BY* parts that act as filters: BYMONTH,
    /// BYWEEKNO, BYYEARDAY, BYMONTHDAY, BYDAY (weekday-only). Parts that
    /// already *generated* the candidate set are not re-applied here.
    private func filterDates(_ dates: [ICalDate], index: Int) -> [ICalDate] {
        let r = rule
        let generated = generatingParts(index: index)
        var out = dates
        if !r.byMonth.isEmpty {
            out = out.filter { r.byMonth.contains($0.month) }
        }
        if !r.byWeekNo.isEmpty {
            out = out.filter { r.byWeekNo.contains(Gregorian.isoWeekNumber(year: $0.year, month: $0.month, day: $0.day)) }
        }
        if !r.byYearDay.isEmpty, !generated.contains(.byYearDay) {
            out = out.filter { r.byYearDay.contains(Gregorian.dayOfYear(year: $0.year, month: $0.month, day: $0.day)) }
        }
        if !r.byMonthDay.isEmpty, !generated.contains(.byMonthDay) {
            out = out.filter { r.byMonthDay.contains($0.day) }
        }
        if !r.byDay.isEmpty, !generated.contains(.byDay), r.byDay.allSatisfy({ $0.ordinal == nil }) {
            out = out.filter { d in
                let dow = Gregorian.dayOfWeek(year: d.year, month: d.month, day: d.day)
                return r.byDay.contains(where: { $0.weekday == dow })
            }
        }
        return out
    }

    // MARK: Sub-daily (SECONDLY / MINUTELY / HOURLY)

    /// Steps the clock from DTSTART by `interval` frequency units at a time
    /// (RFC 5545 3.8.5.3: "If the frequency is less than daily, the start
    /// date-time is the first instance"), and keeps every step that matches
    /// the BYHOUR/BYMINUTE/BYSECOND filters. BYSETPOS applies to the set of
    /// matching times within each day.
    private func nextSubDaily(state: inout ExpansionState) -> Occurrence? {
        let r = rule
        let step = max(1, r.interval) * unitSeconds
        while true {
            if let count = r.count, state.emitted >= count { return nil }
            let t = start.time.addingSeconds(state.subOffset)
            // BYHOUR/BYMINUTE/BYSECOND act as filters on the stepped clock.
            if !r.byHour.isEmpty, !r.byHour.contains(t.hour) {
                state.subOffset += step; continue
            }
            if !r.byMinute.isEmpty, !r.byMinute.contains(t.minute) {
                state.subOffset += step; continue
            }
            if !r.bySecond.isEmpty, !r.bySecond.contains(t.second) {
                state.subOffset += step; continue
            }
            // BYSETPOS: the Nth matching time of the day.
            if !r.bySetPos.isEmpty {
                let matches = matchingTimesOfDay()
                if !matches.contains(t) {
                    state.subOffset += step; continue
                }
                let rank = matches.firstIndex(of: t)!
                if !r.bySetPos.contains(where: { $0 == rank + 1 || $0 == rank + 1 - matches.count }) {
                    state.subOffset += step; continue
                }
            }
            let d = Gregorian.addDays(year: start.date.year, month: start.date.month,
                                      day: start.date.day,
                                      days: state.subOffset / 86400)
            let dt = ICalDateTime(date: d, time: t, kind: .floating)
            if let z = zone, !z.existsLocal(dt) {
                state.subOffset += step; continue
            }
            if let until = rule.until, dt > untilLocal(until) { return nil }
            let occ = makeOccurrence(dt)
            state.emitted += 1
            state.subOffset += step
            return occ
        }
    }

    /// The length of one frequency unit, in seconds.
    private var unitSeconds: Int {
        switch rule.freq {
        case .secondly: return 1
        case .minutely: return 60
        case .hourly: return 3600
        default: return 86400
        }
    }

    /// The times of the day (from DTSTART's day) that pass the BYHOUR/
    /// BYMINUTE/BYSECOND filters, in chronological order. Used to rank a
    /// candidate time for BYSETPOS.
    private func matchingTimesOfDay() -> [ICalTime] {
        let r = rule
        let hours = r.byHour.isEmpty ? Array(0...23) : r.byHour
        let minutes = r.byMinute.isEmpty ? Array(0...59) : r.byMinute
        let seconds = r.bySecond.isEmpty ? Array(0...59) : r.bySecond
        var out: [ICalTime] = []
        for h in hours { for m in minutes { for s in seconds {
            out.append(ICalTime(hour: h, minute: m, second: s))
        }}}
        return out.sorted()
    }

    // MARK: Time expansion (daily and coarser)

    /// The time set for a day, expanding BYHOUR/BYMINUTE/BYSECOND.
    private func timesForDay() -> [ICalTime] {
        let r = rule
        let hours = r.byHour.isEmpty ? [start.time.hour] : r.byHour
        let minutes = r.byMinute.isEmpty ? [start.time.minute] : r.byMinute
        let seconds = r.bySecond.isEmpty ? [start.time.second] : r.bySecond
        var out: [ICalTime] = []
        for h in hours { for m in minutes { for s in seconds {
            out.append(ICalTime(hour: h, minute: m, second: s))
        }}}
        return out.sorted()
    }

    // MARK: BYSETPOS

    /// Applies BYSETPOS to a period's candidate set. Positive positions count
    /// from the start, negative from the end. The result preserves the
    /// BYSETPOS order (RFC: the set is ordered, then positions selected).
    private func applySetPos(_ set: [ICalDateTime]) -> [ICalDateTime] {
        let positions = rule.bySetPos
        if positions.isEmpty { return set }
        var out: [ICalDateTime] = []
        for p in positions {
            if p > 0, p <= set.count {
                out.append(set[p - 1])
            } else if p < 0, -p <= set.count {
                out.append(set[set.count + p])
            }
        }
        return out
    }

    // MARK: Helpers

    private func r_interval() -> Int { max(1, rule.interval) }

    /// The DTSTART's month/day advanced by `months` months.
    private func addMonths(_ year: Int, _ month: Int, _ months: Int) -> (Int, Int) {
        let total = (year * 12 + (month - 1)) + months
        let y = total / 12
        let m = total % 12 + 1
        return (y, m)
    }

    /// The months of a year, restricted to BYMONTH when present.
    private func monthsInYear(_ year: Int) -> [Int] {
        let byMonth = rule.byMonth
        if byMonth.isEmpty { return Array(1...12) }
        return byMonth.sorted()
    }

    /// Resolves a (possibly negative) month-day to a real date, or nil.
    private func resolveMonthDay(_ year: Int, _ month: Int, _ md: Int) -> ICalDate? {
        let dim = Gregorian.daysInMonth(year: year, month: month)
        let day = md > 0 ? md : (dim + md + 1)
        guard day >= 1, day <= dim else { return nil }
        return ICalDate(year: year, month: month, day: day)
    }

    /// Resolves a (possibly negative) year-day to a real date, or nil.
    private func resolveYearDay(_ year: Int, _ yd: Int) -> ICalDate? {
        let daysInYear = Gregorian.isLeap(year) ? 366 : 365
        let doy = yd > 0 ? yd : (daysInYear + yd + 1)
        return Gregorian.date(forDayOfYear: year, dayOfYear: doy)
    }

    /// The `ordinal`-th (1-based, or from the end when negative) weekday in a
    /// month, or nil if it does not exist.
    private func ordinalWeekdayInMonth(_ year: Int, _ month: Int,
                                       _ ordinal: Int, _ weekday: Int) -> ICalDate? {
        let dim = Gregorian.daysInMonth(year: year, month: month)
        var matches: [Int] = []
        for day in 1...dim {
            if Gregorian.dayOfWeek(year: year, month: month, day: day) == weekday {
                matches.append(day)
            }
        }
        if ordinal > 0 {
            return ordinal <= matches.count ? ICalDate(year: year, month: month, day: matches[ordinal - 1]) : nil
        } else {
            let idx = matches.count + ordinal + 1
            return idx >= 1 ? ICalDate(year: year, month: month, day: matches[idx - 1]) : nil
        }
    }

    /// The `ordinal`-th (1-based, or from the end when negative) weekday in a
    /// whole year, or nil if it does not exist. Used for FREQ=YEARLY with an
    /// ordinal BYDAY (RFC 5545 example 24: BYDAY=20MO = 20th Monday of year).
    private func ordinalWeekdayInYear(_ year: Int, _ ordinal: Int, _ weekday: Int) -> ICalDate? {
        let daysInYear = Gregorian.isLeap(year) ? 366 : 365
        var matches: [Int] = []
        for doy in 1...daysInYear {
            if let d = Gregorian.date(forDayOfYear: year, dayOfYear: doy),
               Gregorian.dayOfWeek(year: d.year, month: d.month, day: d.day) == weekday {
                matches.append(doy)
            }
        }
        guard !matches.isEmpty else { return nil }
        let doy: Int
        if ordinal > 0 {
            guard ordinal <= matches.count else { return nil }
            doy = matches[ordinal - 1]
        } else {
            let idx = matches.count + ordinal + 1
            guard idx >= 1 else { return nil }
            doy = matches[idx - 1]
        }
        return Gregorian.date(forDayOfYear: year, dayOfYear: doy)
    }

    /// Clamps a day to the month's length (e.g. Jan 31 -> Mar 31 stays, but a
    /// 31st in a 30-day month becomes the last day).
    private func clampDay(_ year: Int, _ month: Int, _ day: Int) -> ICalDate {
        let dim = Gregorian.daysInMonth(year: year, month: month)
        return ICalDate(year: year, month: month, day: min(day, dim))
    }

    /// The UNTIL value expressed in the expansion's local space.
    private func untilLocal(_ until: ICalDateTime) -> ICalDateTime {
        if until.kind == .utc, let z = zone {
            let local = z.local(fromUTC: foundationDate(until))
            return ICalDateTime(date: local.date, time: local.time, kind: .floating)
        }
        return ICalDateTime(date: until.date, time: until.time, kind: .floating)
    }

    /// Builds an occurrence from a local wall-clock date-time.
    private func makeOccurrence(_ local: ICalDateTime) -> Occurrence {
        if let z = zone {
            let utc = icalDateTimeUTC(z.utc(fromLocal: local))
            return Occurrence(local: local, utc: utc)
        }
        return Occurrence(local: local, utc: nil)
    }
}

/// A lazy, chronological sequence of occurrences for a `RecurrenceEngine`.
public struct Occurrences: Sequence {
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
        public mutating func next() -> Occurrence? {
            engine.next(state: &state)
        }
    }
}
