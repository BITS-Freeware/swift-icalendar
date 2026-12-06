// Periodic (DAILY, WEEKLY, MONTHLY, YEARLY) expansion for RecurrenceEngine.
//
// Ported from a validated reference algorithm (python-dateutil, see
// docs/decisions/0031). The expansion walks a wall-clock (year, month, day)
// cursor forward one FREQ period at a time. For each period it builds a
// "dayset" of candidate day-of-year indices, filters them against precomputed
// per-year bitmasks (BYMONTH, BYWEEKNO, BYDAY, BYMONTHDAY, BYYEARDAY), then
// emits the surviving days at the rule's times. BYSETPOS selects positions
// from the surviving dayset. This mask-based model matches the reference
// exactly, including BYWEEKNO, ordinal BYDAY, BYYEARDAY and WKST.
//
// Weekday convention throughout is 0 = Sunday ... 6 = Saturday (matching
// `Gregorian.dayOfWeek`). The reference uses 0 = Monday ... 6 = Sunday; the
// mask arithmetic is a 7-cycle, so it is invariant to that shift as long as
// every weekday value in a given expression uses the same convention.

extension RecurrenceEngine {

    /// Per-year precomputed masks and the dayset generators, mirroring the
    /// reference's `_iterinfo`. Masks are indexed by 0-based day-of-year and
    /// are 7 days longer than the year to handle cross-year weekly periods.
    struct PeriodicInfo {
        var yearLen = 0
        var nextYearLen = 0
        var yearWeekday = 0        // weekday of Jan 1 (0 = Sunday ... 6)
        var mmask: [Int] = []      // month number per day (1...12)
        var mdaymask: [Int] = []   // day-of-month, positive (1...31)
        var nmdaymask: [Int] = []  // day-of-month, negative (-1 = last)
        var wdaymask: [Int] = []   // weekday per day (0 = Sunday ... 6)
        var mrange: [Int] = []     // cumulative month-start day-of-year (13)
        var wnomask: [Int]?        // 1 if day is in a selected BYWEEKNO week
        var nwdaymask: [Int]?      // 1 if day is an ordinal BYDAY match
        // Not yet built. Not -1: a WEEKLY cursor anchored before 0000-01-01
        // lies in year -1.
        var lastYear = Int.min
        var lastMonth = Int.min
    }

    /// Rebuilds the year masks when `year` changes, and the ordinal-weekday
    /// mask when the (year, month) pair changes. Mirrors `_iterinfo.rebuild`.
    func rebuildPeriodic(_ info: inout PeriodicInfo, year: Int, month: Int) {
        let r = rule
        if year != info.lastYear {
            let leap = Gregorian.isLeap(year)
            info.yearLen = leap ? 366 : 365
            info.nextYearLen = Gregorian.isLeap(year + 1) ? 366 : 365
            info.yearWeekday = Gregorian.dayOfWeek(year: year, month: 1, day: 1)

            let n = info.yearLen + 7
            info.mmask = [Int](repeating: 0, count: n)
            info.mdaymask = [Int](repeating: 0, count: n)
            info.nmdaymask = [Int](repeating: 0, count: n)
            info.wdaymask = [Int](repeating: 0, count: n)
            info.mrange = [Int](repeating: 0, count: 13)

            var cum = 0
            for m in 1...12 {
                info.mrange[m - 1] = cum
                let dim = Gregorian.daysInMonth(year: year, month: m)
                for d in 1...dim {
                    let i = cum + d - 1
                    info.mmask[i] = m
                    info.mdaymask[i] = d
                    info.nmdaymask[i] = d - dim - 1
                    info.wdaymask[i] = Gregorian.dayOfWeek(year: year, month: m, day: d)
                }
                cum += dim
            }
            info.mrange[12] = cum
            // Cross-year tail: the 7 days after the year belong to next Jan.
            for k in 0..<7 {
                let i = info.yearLen + k
                let d = k + 1
                info.mmask[i] = 1
                info.mdaymask[i] = d
                info.nmdaymask[i] = d - 32 // January: d - 31 - 1
                info.wdaymask[i] = Gregorian.dayOfWeek(year: year + 1, month: 1, day: d)
            }

            // BYWEEKNO mask.
            if r.byWeekNo.isEmpty {
                info.wnomask = nil
            } else {
                let wkst = r.wkst
                var wnomask = [Int](repeating: 0, count: n)
                let no1wkst0 = (7 - info.yearWeekday + wkst) % 7
                var no1wkst = no1wkst0
                let firstwkst = no1wkst0
                var wyearlen: Int
                if no1wkst >= 4 {
                    no1wkst = 0
                    // Python-style modulo: always non-negative.
                    let pyMod = ((info.yearWeekday - wkst) % 7 + 7) % 7
                    wyearlen = info.yearLen + pyMod
                } else {
                    wyearlen = info.yearLen - no1wkst
                }
                let div = wyearlen / 7
                let mod = wyearlen % 7
                let numweeks = div + mod / 4
                for var wn in r.byWeekNo {
                    if wn < 0 { wn += numweeks + 1 }
                    guard wn > 0, wn <= numweeks else { continue }
                    var i: Int
                    if wn > 1 {
                        i = no1wkst + (wn - 1) * 7
                        if no1wkst != firstwkst { i -= 7 - firstwkst }
                    } else {
                        i = no1wkst
                    }
                    for _ in 0..<7 {
                        wnomask[i] = 1
                        i += 1
                        if info.wdaymask[i] == wkst { break }
                    }
                }
                if r.byWeekNo.contains(1) {
                    var i = no1wkst + numweeks * 7
                    if no1wkst != firstwkst { i -= 7 - firstwkst }
                    if i < info.yearLen {
                        for _ in 0..<7 {
                            wnomask[i] = 1
                            i += 1
                            if info.wdaymask[i] == wkst { break }
                        }
                    }
                }
                if no1wkst != 0 {
                    // Days at the start of this year that belong to the last
                    // week of last year. Mirror the reference exactly: compute
                    // last year's last week number (or -1 if -1 was requested),
                    // then mark the leading days if that number is requested.
                    var lnumweeks: Int
                    if r.byWeekNo.contains(-1) {
                        lnumweeks = -1
                    } else {
                        let lyearweekday = Gregorian.dayOfWeek(year: year - 1, month: 1, day: 1)
                        let lno1wkst = (7 - lyearweekday + wkst) % 7
                        let lyearlen = Gregorian.isLeap(year - 1) ? 366 : 365
                        if lno1wkst >= 4 {
                            lnumweeks = 52 + (lyearlen + (lyearweekday - wkst) % 7) % 7 / 4
                        } else {
                            lnumweeks = 52 + (info.yearLen - no1wkst) % 7 / 4
                        }
                    }
                    if r.byWeekNo.contains(lnumweeks) {
                        for i in 0..<no1wkst { wnomask[i] = 1 }
                    }
                }
                info.wnomask = wnomask
            }
        }

        // Ordinal-weekday (BYDAY with an ordinal) mask.
        let byNWeekday: [(wday: Int, n: Int)] = r.byDay.compactMap { bd in
            bd.ordinal.map { n in (bd.weekday, n) }
        }
        if !byNWeekday.isEmpty && (month != info.lastMonth || year != info.lastYear) {
            var ranges: [(Int, Int)] = []
            switch r.freq {
            case .yearly:
                if r.byMonth.isEmpty {
                    ranges = [(0, info.yearLen)]
                } else {
                    for m in r.byMonth { ranges.append((info.mrange[m - 1], info.mrange[m])) }
                }
            case .monthly:
                ranges = [(info.mrange[month - 1], info.mrange[month])]
            default:
                break
            }
            if !ranges.isEmpty {
                var nwdaymask = [Int](repeating: 0, count: info.yearLen)
                for (first, last0) in ranges {
                    let last = last0 - 1
                    for (wday, n) in byNWeekday {
                        var i: Int
                        // An ordinal past the range's length selects nothing;
                        // stop before indexing outside the masks.
                        if n < 0 {
                            i = last + (n + 1) * 7
                            guard i >= first else { continue }
                            // Reference uses Python's floored % (non-negative).
                            i -= flooredMod(info.wdaymask[i] - wday, 7)
                        } else {
                            i = first + (n - 1) * 7
                            guard i <= last else { continue }
                            i += (7 - info.wdaymask[i] + wday) % 7
                        }
                        if i >= first && i <= last { nwdaymask[i] = 1 }
                    }
                }
                info.nwdaymask = nwdaymask
            }
        }

        info.lastYear = year
        info.lastMonth = month
    }

    /// The next periodic occurrence, or nil when the rule is exhausted.
    ///
    /// The cursor (pYear/pMonth/pDay) points at the START of the current
    /// FREQ period. Each period's full candidate list (all matching days x
    /// all times, sorted) is built once and stored in `state.candidates`;
    /// `state.periodCursor` steps through it. When the list is exhausted the
    /// cursor advances to the next period and the list is rebuilt.
    func nextPeriodic(state: inout ExpansionState) -> Occurrence? {
        let r = rule
        let interval = r_interval()
        let wkst = r.wkst
        let until = r.until.map { untilLocal($0) }
        let count = r.count

        // Plain (non-ordinal) BYDAY weekdays and the other day-level sets.
        // The weekday mask check uses ALL BYDAY weekdays (plain and ordinal),
        // mirroring the reference's `byweekday`; the ordinal mask check is
        // separate and only applies when an ordinal BYDAY is present.
        //
        // The reference bakes DTSTART defaults into these sets at parse time,
        // and only when NO day-level part (BYWEEKNO, BYYEARDAY, BYMONTHDAY,
        // BYDAY) is present at all. We mirror that here by folding the
        // defaults into the sets, so the filter below just checks the
        // (possibly-defaulted) sets and never adds a separate default check.
        var byWeekdaySet = Set(r.byDay.map { $0.weekday })
        // Weekdays without an ordinal: alternatives to the ordinal ones.
        let plainWeekdaySet = Set(r.byDay.filter { $0.ordinal == nil }.map { $0.weekday })
        var byMonthSet = Set(r.byMonth)
        var byMonthDaySet = Set(r.byMonthDay)
        let byYearDaySet = Set(r.byYearDay)
        let hasByYearDay = !r.byYearDay.isEmpty
        let bySetPos = r.bySetPos
        let hasBySetPos = !bySetPos.isEmpty

        let noDayLevel = r.byWeekNo.isEmpty && r.byYearDay.isEmpty
            && r.byMonthDay.isEmpty && r.byDay.isEmpty
        if noDayLevel {
            switch r.freq {
            case .yearly:
                if byMonthSet.isEmpty { byMonthSet = [start.date.month] }
                byMonthDaySet = [start.date.day]
            case .monthly:
                byMonthDaySet = [start.date.day]
            case .weekly:
                byWeekdaySet = [Gregorian.dayOfWeek(
                    year: start.date.year, month: start.date.month,
                    day: start.date.day)]
            default:
                break
            }
        }
        let hasAnyByDay = !byWeekdaySet.isEmpty
        let hasByMonthDay = !byMonthDaySet.isEmpty

        // Times: DTSTART's time, or the Cartesian product of BYHOUR/BYMINUTE/
        // BYSECOND (each defaulting to DTSTART's component when absent).
        let timeset: [ICalTime]
        if r.hasSubDailyBy {
            let hs = r.byHour.isEmpty ? [start.time.hour] : r.byHour.sorted()
            let ms = r.byMinute.isEmpty ? [start.time.minute] : r.byMinute.sorted()
            let ss = r.bySecond.isEmpty ? [start.time.second] : r.bySecond.sorted()
            var t: [ICalTime] = []
            for h in hs { for m in ms { for s in ss { t.append(ICalTime(hour: h, minute: m, second: s)) } } }
            t.sort()
            timeset = t
        } else {
            timeset = [ICalTime(hour: start.time.hour, minute: start.time.minute, second: start.time.second)]
        }

        // Initialize the cursor to the start of DTSTART's period, once.
        if !state.pStarted {
            state.pStarted = true
            state.pYear = start.date.year
            state.pMonth = start.date.month
            state.pDay = start.date.day
            state.pWeekday = Gregorian.dayOfWeek(year: start.date.year, month: start.date.month, day: start.date.day)
            state.pInfo = PeriodicInfo()
            // Anchor WEEKLY at the week-start (wkst) day of DTSTART's week.
            if r.freq == .weekly {
                let back = (state.pWeekday - wkst + 7) % 7
                var d = start.date.day - back
                var m = start.date.month
                var y = start.date.year
                while d < 1 {
                    m -= 1
                    if m < 1 { m = 12; y -= 1 }
                    d += Gregorian.daysInMonth(year: y, month: m)
                }
                state.pDay = d; state.pMonth = m; state.pYear = y
            }
            rebuildPeriodic(&state.pInfo, year: state.pYear, month: state.pMonth)
            state.candidates = []
            state.periodCursor = 0
        }

        var info = state.pInfo
        var year = state.pYear
        var month = state.pMonth
        var day = state.pDay
        var weekday = state.pWeekday

        // Safety cap (mirrors the reference's MAXYEAR guard).
        for _ in 0..<1_000_000 {
            // COUNT: stop once we have emitted enough occurrences.
            if let count = count, state.emitted >= count {
                state.pInfo = info; state.pYear = year; state.pMonth = month
                state.pDay = day; state.pWeekday = weekday
                return nil
            }
            // Past the last representable year: exhausted (also on later calls).
            if year > Self.maxYear { return nil }

            // Rebuild the period's candidate list when we are at a fresh
            // period (cursor at the start of the list).
            if state.periodCursor == 0 {
                state.candidates = buildPeriodCandidates(
                    year: year, month: month, day: day, weekday: weekday,
                    info: &info, r: r, wkst: wkst,
                    byWeekdaySet: byWeekdaySet, plainWeekdaySet: plainWeekdaySet, hasAnyByDay: hasAnyByDay,
                    byMonthSet: byMonthSet, byMonthDaySet: byMonthDaySet, hasByMonthDay: hasByMonthDay,
                    byYearDaySet: byYearDaySet, hasByYearDay: hasByYearDay,
                    bySetPos: bySetPos, hasBySetPos: hasBySetPos, timeset: timeset)
            }

            // Emit the next candidate from the current period.
            if state.periodCursor < state.candidates.count {
                let res = state.candidates[state.periodCursor]
                state.periodCursor += 1
                if let until = until, res > until {
                    state.pInfo = info; state.pYear = year; state.pMonth = month
                    state.pDay = day; state.pWeekday = weekday
                    return nil
                }
                if res >= start {
                    // RFC 5545 3.8.5.3: a nonexistent local time (inside a DST
                    // gap) is skipped and does not count toward COUNT.
                    if let z = zone, !z.existsLocal(res) {
                        continue
                    }
                    state.emitted += 1
                    return makeOccurrence(res)
                }
                // res < start: skip (still counts as consumed for the period).
                continue
            }

            // Period exhausted. The candidates of a period depend only on its
            // position in the 400-year Gregorian cycle, so a full cycle of
            // empty periods proves that no later period has any.
            state.emptyPeriods = state.candidates.isEmpty ? state.emptyPeriods + 1 : 0
            if state.emptyPeriods >= Self.periodsPerGregorianCycle(r.freq) {
                state.pInfo = info
                return nil
            }

            // Advance the cursor to the next period.
            switch r.freq {
            case .yearly:
                year += interval
            case .monthly:
                month += interval
                if month > 12 {
                    let div = month / 12
                    let mod = month % 12
                    month = mod
                    year += div
                    if month == 0 { month = 12; year -= 1 }
                }
            case .weekly:
                // Cursor is at the wkst day; advance by interval weeks.
                day += interval * 7
                weekday = wkst
                normalizeCursor(&year, &month, &day)
            case .daily:
                day += interval
                normalizeCursor(&year, &month, &day)
            default:
                break
            }
            state.pYear = year; state.pMonth = month
            state.pDay = day; state.pWeekday = weekday
            state.periodCursor = 0
            if year > Self.maxYear {
                state.pInfo = info
                return nil
            }
            // Refresh the per-year masks (mirrors the reference's fixday path
            // when a weekly or daily cursor crosses into a new month or year).
            rebuildPeriodic(&info, year: year, month: month)
            state.pInfo = info
        }
        state.gaveUp = true
        return nil
    }
}
