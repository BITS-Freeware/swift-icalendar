// Periodic (daily and coarser) expansion for RecurrenceEngine.

extension RecurrenceEngine {

    func nextPeriodic(state: inout ExpansionState) -> Occurrence? {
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
    func periodCandidates(index: Int) -> [ICalDateTime]? {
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
    func dailyDates(period: Int) -> [ICalDate] {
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
    func weeklyDates(period: Int) -> [ICalDate] {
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
    func monthlyDates(period: Int) -> [ICalDate] {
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
    func yearlyDates(period: Int) -> [ICalDate] {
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
    func generatingParts(index: Int) -> Set<ByPart> {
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

    enum ByPart { case byYearDay, byMonthDay, byDay }

    /// Applies the date-level BY* parts that act as filters: BYMONTH,
    /// BYWEEKNO, BYYEARDAY, BYMONTHDAY, BYDAY (weekday-only). Parts that
    /// already *generated* the candidate set are not re-applied here.
    func filterDates(_ dates: [ICalDate], index: Int) -> [ICalDate] {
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
}
