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
        var lastYear = -1
        var lastMonth = -1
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
                info.nmdaymask[i] = d - 31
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
                        if n < 0 {
                            i = last + (n + 1) * 7
                            // Reference uses Python's floored % (non-negative).
                            i -= flooredMod(info.wdaymask[i] - wday, 7)
                        } else {
                            i = first + (n - 1) * 7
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
        if state.pYear == 0 {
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

            // Rebuild the period's candidate list when we are at a fresh
            // period (cursor at the start of the list).
            if state.periodCursor == 0 {
                state.candidates = buildPeriodCandidates(
                    year: year, month: month, day: day, weekday: weekday,
                    info: &info, r: r, wkst: wkst,
                    byWeekdaySet: byWeekdaySet, hasAnyByDay: hasAnyByDay,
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

            // Period exhausted: advance the cursor to the next period.
            switch r.freq {
            case .yearly:
                year += interval
                if year > 9999 {
                    state.pInfo = info; state.pYear = year; state.pMonth = month
                    state.pDay = day; state.pWeekday = weekday
                    return nil
                }
                rebuildPeriodic(&info, year: year, month: month)
            case .monthly:
                month += interval
                if month > 12 {
                    let div = month / 12
                    let mod = month % 12
                    month = mod
                    year += div
                    if month == 0 { month = 12; year -= 1 }
                    if year > 9999 {
                        state.pInfo = info; state.pYear = year; state.pMonth = month
                        state.pDay = day; state.pWeekday = weekday
                        return nil
                    }
                }
                rebuildPeriodic(&info, year: year, month: month)
            case .weekly:
                // Cursor is at the wkst day; advance by interval weeks.
                day += interval * 7
                weekday = wkst
                normalizeCursor(&year, &month, &day)
                // Mirror the reference's fixday path: refresh the per-year
                // masks when the cursor overflowed into a new month/year.
                rebuildPeriodic(&info, year: year, month: month)
            case .daily:
                day += interval
                normalizeCursor(&year, &month, &day)
                rebuildPeriodic(&info, year: year, month: month)
            default:
                break
            }
            state.pInfo = info; state.pYear = year; state.pMonth = month
            state.pDay = day; state.pWeekday = weekday
            state.periodCursor = 0
        }
        state.gaveUp = true
        return nil
    }

    /// Builds the sorted candidate list for the period starting at the cursor.
    private func buildPeriodCandidates(
        year: Int, month: Int, day: Int, weekday: Int,
        info: inout PeriodicInfo, r: Recur, wkst: Int,
        byWeekdaySet: Set<Int>, hasAnyByDay: Bool,
        byMonthSet: Set<Int>, byMonthDaySet: Set<Int>, hasByMonthDay: Bool,
        byYearDaySet: Set<Int>, hasByYearDay: Bool,
        bySetPos: [Int], hasBySetPos: Bool, timeset: [ICalTime]
    ) -> [ICalDateTime] {
        let dayLen = info.yearLen
        var dayset = [Int?](repeating: nil, count: dayLen + 7)
        var startIdx = 0
        var endIdx = 0
        switch r.freq {
        case .yearly:
            for i in 0..<dayLen { dayset[i] = i }
            startIdx = 0; endIdx = dayLen
        case .monthly:
            let s = info.mrange[month - 1]
            let e = info.mrange[month]
            for i in s..<e { dayset[i] = i }
            startIdx = s; endIdx = e
        case .weekly:
            let i0 = Gregorian.dayOfYear(year: year, month: month, day: day) - 1
            startIdx = i0
            var i = i0
            for _ in 0..<7 {
                dayset[i] = i
                i += 1
                if info.wdaymask[i] == wkst { break }
            }
            endIdx = i
        case .daily:
            let i0 = Gregorian.dayOfYear(year: year, month: month, day: day) - 1
            dayset[i0] = i0
            startIdx = i0; endIdx = i0 + 1
        default:
            break
        }

        // Filter the dayset against the day-level BY* parts.
        //
        // Mirrors the reference (python-dateutil) exactly. Different BY*
        // parts are ANDed (a day is dropped if ANY present part rejects it).
        // DTSTART defaults are already folded into byMonthSet / byMonthDaySet
        // / byWeekdaySet by the caller (applied only when no day-level part
        // is present), so there is no separate default check here.

        for i in startIdx..<endIdx {
            guard dayset[i] != nil else { continue }
            var drop = false
            if !byMonthSet.isEmpty && !byMonthSet.contains(info.mmask[i]) { drop = true }
            if let wnomask = info.wnomask, wnomask[i] == 0 { drop = true }
            if hasAnyByDay && !byWeekdaySet.contains(info.wdaymask[i]) { drop = true }
            if let nwdaymask = info.nwdaymask, nwdaymask[i] == 0 { drop = true }
            if hasByMonthDay {
                let pos = info.mdaymask[i]
                let neg = info.nmdaymask[i]
                if !byMonthDaySet.contains(pos) && !byMonthDaySet.contains(neg) { drop = true }
            }
            if hasByYearDay {
                // Mirror the reference exactly. In-year days (i < dayLen)
                // match on i+1 (positive) or i-dayLen (negative, Jan 1 =
                // -yearLen). Cross-year tail days (i >= dayLen) match on
                // i+1-dayLen (next year's positive) or
                // i-dayLen-nextYearLen (next year's negative).
                let keep: Bool
                if i < dayLen {
                    keep = byYearDaySet.contains(i + 1)
                        || byYearDaySet.contains(i - dayLen)
                } else {
                    keep = byYearDaySet.contains(i + 1 - dayLen)
                        || byYearDaySet.contains(i - dayLen - info.nextYearLen)
                }
                if !keep { drop = true }
            }
            if drop { dayset[i] = nil }
        }

        // Build the candidate list.
        //
        // A dayset index `di` is a 0-based day-of-year in the cursor's year,
        // but for WEEKLY periods the dayset can run past the end of the year
        // (cross-year weeks). Those tail days (di >= dayLen) belong to the
        // next year, so the date is built in year+1 with dayOfYear di+1-dayLen.
        // This mirrors the reference's ordinal arithmetic.
        func dateForIndex(_ di: Int) -> ICalDate? {
            if di < dayLen {
                return Gregorian.date(forDayOfYear: year, dayOfYear: di + 1)
            } else {
                return Gregorian.date(forDayOfYear: year + 1, dayOfYear: di + 1 - dayLen)
            }
        }
        var result: [ICalDateTime] = []
        if hasBySetPos {
            let survivors = dayset[startIdx..<endIdx].compactMap { $0 }
            let tl = timeset.count
            for pos in bySetPos {
                // Mirror the reference's divmod: positive pos uses (pos-1),
                // negative pos uses pos, and the split is a FLOOR division so
                // a negative daypos counts from the end of the survivor list.
                let (daypos, timepos): (Int, Int)
                if pos < 0 {
                    let q = floorDiv(pos, tl)
                    daypos = q
                    timepos = pos - q * tl
                } else {
                    daypos = (pos - 1) / tl
                    timepos = (pos - 1) % tl
                }
                let idx = daypos < 0 ? survivors.count + daypos : daypos
                guard idx >= 0, idx < survivors.count,
                      timepos >= 0, timepos < tl else { continue }
                let i = survivors[idx]
                let t = timeset[timepos]
                guard let date = dateForIndex(i) else { continue }
                let res = ICalDateTime(date: date, time: t, kind: .floating)
                if !result.contains(res) { result.append(res) }
            }
            result.sort()
        } else {
            for i in startIdx..<endIdx {
                guard let di = dayset[i] else { continue }
                guard let date = dateForIndex(di) else { continue }
                for t in timeset {
                    result.append(ICalDateTime(date: date, time: t, kind: .floating))
                }
            }
            result.sort()
        }
        return result
    }

    /// Floor division (Python `//` semantics): the quotient rounds toward
    /// negative infinity, so the remainder is always non-negative. Needed to
    /// mirror the reference's `divmod` for negative BYSETPOS values.
    private func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return r < 0 ? q - 1 : q
    }

    /// Floored modulo (Python `%` semantics): always non-negative for a
    /// positive modulus. Needed to mirror the reference's ordinal-weekday
    /// mask arithmetic, which relies on Python's non-negative `%`.
    private func flooredMod(_ a: Int, _ b: Int) -> Int {
        let r = a % b
        return r < 0 ? r + b : r
    }

    /// Normalizes a (year, month, day) cursor after a day offset, carrying
    /// overflow into the month and year.
    private func normalizeCursor(_ year: inout Int, _ month: inout Int, _ day: inout Int) {
        while day > Gregorian.daysInMonth(year: year, month: month) {
            day -= Gregorian.daysInMonth(year: year, month: month)
            month += 1
            if month > 12 { month = 1; year += 1 }
        }
        while day < 1 {
            month -= 1
            if month < 1 { month = 12; year -= 1 }
            day += Gregorian.daysInMonth(year: year, month: month)
        }
    }
}
