// Sub-daily (SECONDLY / MINUTELY / HOURLY) expansion for RecurrenceEngine.

extension RecurrenceEngine {

    /// Steps the clock from DTSTART by `interval` frequency units at a time
    /// (RFC 5545 3.8.5.3: "If the frequency is less than daily, the start
    /// date-time is the first instance"), and keeps every step that matches
    /// the BYHOUR/BYMINUTE/BYSECOND filters. BYSETPOS applies to the set of
    /// matching times within each day.
    func nextSubDaily(state: inout ExpansionState) -> Occurrence? {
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
    var unitSeconds: Int {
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
    func matchingTimesOfDay() -> [ICalTime] {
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
