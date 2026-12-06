// Sub-daily (HOURLY, MINUTELY, SECONDLY) expansion for RecurrenceEngine.
//
// Ported from a validated reference algorithm (see docs/decisions/0031).
// The expansion walks a wall-clock (year, month, day, hour, minute, second)
// forward one FREQ step at a time, applying the date-level BY* parts as a
// per-day filter and the sub-daily BY* parts (BYHOUR/BYMINUTE/BYSECOND) to
// build each step's timeset. BYSETPOS is applied to the timeset before
// emission. This handles the clock jumps that BY* parts cause, which a flat
// "seconds from DTSTART" offset cannot represent.

extension RecurrenceEngine {

    func nextSubDaily(state: inout ExpansionState) -> Occurrence? {
        let r = rule
        // Sub-unit default sets (from DTSTART) when the frequency is at or
        // above that level and no BY* part is present.
        let tm: [Int] = r.byMinute.isEmpty ? [start.time.minute] : r.byMinute.sorted()
        let ts: [Int] = r.bySecond.isEmpty ? [start.time.second] : r.bySecond.sorted()
        let byHourSet = Set(r.byHour)
        let byMinuteSet = Set(r.byMinute)
        let bySecondSet = Set(r.bySecond)
        let hasByHour = !r.byHour.isEmpty
        let hasByMinute = !r.byMinute.isEmpty
        let hasBySecond = !r.bySecond.isEmpty

        // Initialize the clock to DTSTART on the first call only; subsequent
        // calls resume from the stored clock state.
        if !state.subStarted {
            state.subStarted = true
            state.subY = start.date.year
            state.subM = start.date.month
            state.subD = start.date.day
            state.subH = start.time.hour
            state.subMI = start.time.minute
            state.subSE = start.time.second
            state.subTimeset = subTimeset(h: state.subH, mi: state.subMI, se: state.subSE,
                                          tm: tm, ts: ts,
                                          hasByHour: hasByHour, hasByMinute: hasByMinute,
                                          hasBySecond: hasBySecond,
                                          byHourSet: byHourSet, byMinuteSet: byMinuteSet,
                                          bySecondSet: bySecondSet)
            state.subTimesetCursor = 0
            state.subFirstDay = true
        }

        // Safety cap (mirrors the reference algorithm).
        for _ in 0..<200_000 {
            // COUNT: stop once we have emitted enough occurrences.
            if let count = r.count, state.emitted >= count {
                return nil
            }
            // Past the last representable year: exhausted.
            if state.subY > Self.maxYear { return nil }
            // Day-level BY* filter.
            if !subDayPasses(y: state.subY, m: state.subM, d: state.subD) {
                // Like the reference: jump to this day's last FREQ step,
                // keeping the INTERVAL phase, then advance into the next day
                // below. (Restarting at 00:00:00 would lose the phase.)
                let interval = r_interval()
                switch r.freq {
                case .hourly:
                    state.subH += ((23 - state.subH) / interval) * interval
                case .minutely:
                    state.subMI += ((1439 - (state.subH * 60 + state.subMI)) / interval) * interval
                default:
                    let elapsed = state.subH * 3600 + state.subMI * 60 + state.subSE
                    state.subSE += ((86399 - elapsed) / interval) * interval
                }
                state.subTimesetCursor = state.subTimeset.count
            }
            // Emit the next time in the current day's timeset (cursor-based).
            if state.subTimesetCursor < state.subTimeset.count {
                let t = state.subTimeset[state.subTimesetCursor]
                state.subTimesetCursor += 1
                let dt = ICalDateTime(date: ICalDate(year: state.subY, month: state.subM, day: state.subD),
                                      time: t, kind: .floating)
                // First day: drop occurrences before DTSTART.
                if state.subFirstDay && dt < start { continue }
                // Skip non-existent local times (DST gaps).
                if let z = zone, !z.existsLocal(dt) { continue }
                // UNTIL: stop once we pass it.
                if let until = r.until, dt > untilLocal(until) {
                    state.subFirstDay = false
                    return nil
                }
                let occ = makeOccurrence(dt)
                state.emitted += 1
                state.subFirstDay = false
                // COUNT: stop once we have emitted enough occurrences.
                if let count = r.count, state.emitted >= count {
                    return occ
                }
                return occ
            }
            // All times in the current timeset emitted; advance the clock.
            if !subAdvanceClock(&state, interval: r_interval(),
                                hasByHour: hasByHour, hasByMinute: hasByMinute,
                                hasBySecond: hasBySecond,
                                byHourSet: byHourSet, byMinuteSet: byMinuteSet,
                                bySecondSet: bySecondSet) {
                return nil // no more valid times (UNTIL or infinite loop guard)
            }
            state.subTimeset = subTimeset(h: state.subH, mi: state.subMI, se: state.subSE,
                                          tm: tm, ts: ts,
                                          hasByHour: hasByHour, hasByMinute: hasByMinute,
                                          hasBySecond: hasBySecond,
                                          byHourSet: byHourSet, byMinuteSet: byMinuteSet,
                                          bySecondSet: bySecondSet)
            state.subTimesetCursor = 0
            state.subFirstDay = false
            subNormalizeDay(&state)
        }
        state.gaveUp = true
        return nil
    }

    /// The date-level BY* parts that act as filters for a sub-daily day:
    /// BYMONTH, BYWEEKNO, BYYEARDAY, BYMONTHDAY, BYDAY (weekday-only).
    /// Negative values are handled per RFC 5545 (e.g. -1 = last).
    private func subDayPasses(y: Int, m: Int, d: Int) -> Bool {
        let r = rule
        if !r.byMonth.isEmpty && !r.byMonth.contains(m) { return false }
        if !r.byWeekNo.isEmpty {
            let w = Gregorian.isoWeekNumber(year: y, month: m, day: d)
            let nw = Gregorian.isoWeekNumber(year: y, month: 12, day: 28)
            let ok = r.byWeekNo.contains { v in
                v > 0 ? v == w : nw + v + 1 == w
            }
            if !ok { return false }
        }
        if !r.byYearDay.isEmpty {
            let doy = Gregorian.dayOfYear(year: y, month: m, day: d)
            let L = Gregorian.isLeap(y) ? 366 : 365
            let ok = r.byYearDay.contains { v in
                v > 0 ? v == doy : L + v + 1 == doy
            }
            if !ok { return false }
        }
        if !r.byMonthDay.isEmpty {
            let L = Gregorian.daysInMonth(year: y, month: m)
            let ok = r.byMonthDay.contains { v in
                v > 0 ? v == d : L + v + 1 == d
            }
            if !ok { return false }
        }
        if !r.byDay.isEmpty {
            // An ordinal is meaningless below MONTHLY; like the reference,
            // match the weekday alone rather than dropping the filter.
            let dow = Gregorian.dayOfWeek(year: y, month: m, day: d)
            if !r.byDay.contains(where: { $0.weekday == dow }) { return false }
        }
        return true
    }

    /// The timeset for the current clock position, before BYSETPOS.
    private func subTimeset(h: Int, mi: Int, se: Int,
                            tm: [Int], ts: [Int],
                            hasByHour: Bool, hasByMinute: Bool, hasBySecond: Bool,
                            byHourSet: Set<Int>, byMinuteSet: Set<Int>, bySecondSet: Set<Int>) -> [ICalTime] {
        let r = rule
        // Initial gate: if the current clock time is not in a BY* set, the
        // timeset is empty (no emission this step).
        if hasByHour && !byHourSet.contains(h) { return [] }
        if (r.freq == .minutely || r.freq == .secondly), hasByMinute, !byMinuteSet.contains(mi) { return [] }
        if r.freq == .secondly, hasBySecond, !bySecondSet.contains(se) { return [] }
        var set: [ICalTime]
        switch r.freq {
        case .hourly:
            var out: [ICalTime] = []
            for mm in tm { for ss in ts { out.append(ICalTime(hour: h, minute: mm, second: ss)) } }
            set = out.sorted()
        case .minutely:
            var out: [ICalTime] = []
            for ss in ts { out.append(ICalTime(hour: h, minute: mi, second: ss)) }
            set = out.sorted()
        default: // .secondly
            set = [ICalTime(hour: h, minute: mi, second: se)]
        }
        // BYSETPOS: select positions from the (ordered) timeset, dedupe.
        if !r.bySetPos.isEmpty, !set.isEmpty {
            let n = set.count
            var sel: [ICalTime] = []
            for sp in r.bySetPos {
                let idx = sp > 0 ? sp - 1 : n + sp
                if idx >= 0 && idx < n { sel.append(set[idx]) }
            }
            set = Array(Set(sel)).sorted()
        }
        return set
    }

    /// Advance the clock by one FREQ step. Returns false when no valid time
    /// exists (the reference algorithm's `if not valid: break`).
    @discardableResult
    private func subAdvanceClock(_ state: inout ExpansionState, interval: Int,
                                 hasByHour: Bool, hasByMinute: Bool, hasBySecond: Bool,
                                 byHourSet: Set<Int>, byMinuteSet: Set<Int>, bySecondSet: Set<Int>) -> Bool {
        let r = rule
        switch r.freq {
        case .hourly:
            if hasByHour {
                let (nd, h) = subModDistance(value: state.subH, byxxx: byHourSet, base: 24, interval: interval)
                state.subH = h
                state.subD += nd
            } else {
                let nd = (state.subH + interval) / 24
                let h = (state.subH + interval) % 24
                state.subH = h
                state.subD += nd
            }
        case .minutely:
            let repRate = 24 * 60
            let g = subGcd(interval, repRate)
            var valid = false
            for _ in 0..<(repRate / g) {
                var nh: Int
                if hasByMinute {
                    let (d, m) = subModDistance(value: state.subMI, byxxx: byMinuteSet, base: 60, interval: interval)
                    nh = d
                    state.subMI = m
                } else {
                    nh = (state.subMI + interval) / 60
                    state.subMI = (state.subMI + interval) % 60
                }
                let div = (state.subH + nh) / 24
                let h = (state.subH + nh) % 24
                state.subH = h
                if div > 0 { state.subD += div }
                if !hasByHour || byHourSet.contains(state.subH) {
                    valid = true
                    break
                }
            }
            if !valid { return false }
        default: // .secondly
            let repRate = 24 * 3600
            let g = subGcd(interval, repRate)
            var valid = false
            for _ in 0..<(repRate / g) {
                var nm: Int
                if hasBySecond {
                    let (d, s) = subModDistance(value: state.subSE, byxxx: bySecondSet, base: 60, interval: interval)
                    nm = d
                    state.subSE = s
                } else {
                    nm = (state.subSE + interval) / 60
                    state.subSE = (state.subSE + interval) % 60
                }
                let div = (state.subMI + nm) / 60
                let mi = (state.subMI + nm) % 60
                state.subMI = mi
                if div > 0 {
                    state.subH += div
                    let d2 = state.subH / 24
                    state.subH = state.subH % 24
                    if d2 > 0 { state.subD += d2 }
                }
                if (!hasByHour || byHourSet.contains(state.subH)) &&
                    (!hasByMinute || byMinuteSet.contains(state.subMI)) &&
                    (!hasBySecond || bySecondSet.contains(state.subSE)) {
                    valid = true
                    break
                }
            }
            if !valid { return false }
        }
        return true
    }

    /// The reference algorithm's `mod_distance`: advance `value` by `interval`
    /// (mod `base`) until it lands in `byxxx`, counting the number of full
    /// cycles (`acc`) as the day carry.
    private func subModDistance(value: Int, byxxx: Set<Int>, base: Int, interval: Int) -> (Int, Int) {
        var acc = 0
        var v = value
        for _ in 1...base {
            let div = (v + interval) / base
            v = (v + interval) % base
            acc += div
            if byxxx.contains(v) {
                return (acc, v)
            }
        }
        return (0, value) // unreachable for valid input
    }

    /// Normalize the day when it exceeds 28 (month/year rollover).
    private func subNormalizeDay(_ state: inout ExpansionState) {
        // A carry of more days than 10,000 years holds (a huge INTERVAL)
        // lands past the last supported year; skip the month-by-month walk.
        if state.subD > Self.maxInterval(.daily) {
            state.subY = Self.maxYear + 1
            state.subD = 1
            return
        }
        if state.subD > 28 {
            var L = Gregorian.daysInMonth(year: state.subY, month: state.subM)
            while state.subD > L {
                state.subD -= L
                state.subM += 1
                if state.subM == 13 { state.subM = 1; state.subY += 1 }
                L = Gregorian.daysInMonth(year: state.subY, month: state.subM)
            }
        }
    }

    /// Greatest common divisor (Euclid).
    private func subGcd(_ a: Int, _ b: Int) -> Int {
        var x = a, y = b
        while y != 0 { let t = x % y; x = y; y = t }
        return x
    }

    // MARK: Time expansion (daily and coarser)

    /// The time set for a day, expanding BYHOUR/BYMINUTE/BYSECOND.
    func timesForDay() -> [ICalTime] {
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
    func applySetPos(_ set: [ICalDateTime]) -> [ICalDateTime] {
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
}
