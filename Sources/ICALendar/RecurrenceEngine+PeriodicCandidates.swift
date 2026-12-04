// Candidate-list construction and cursor helpers for periodic (DAILY and
// coarser) expansion. Split from RecurrenceEngine+Periodic.swift.

extension RecurrenceEngine {
    /// Builds the sorted candidate list for the period starting at the cursor.
    func buildPeriodCandidates(
        year: Int, month: Int, day: Int, weekday: Int,
        info: inout PeriodicInfo, r: Recur, wkst: Int,
        byWeekdaySet: Set<Int>, plainWeekdaySet: Set<Int>, hasAnyByDay: Bool,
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
        // Mirrors the reference (python-dateutil), except that mixed ordinal
        // and plain BYDAY values are a union (see below). Different BY*
        // parts are ANDed (a day is dropped if ANY present part rejects it).
        // DTSTART defaults are already folded into byMonthSet / byMonthDaySet
        // / byWeekdaySet by the caller (applied only when no day-level part
        // is present), so there is no separate default check here.

        for i in startIdx..<endIdx {
            guard dayset[i] != nil else { continue }
            var drop = false
            if !byMonthSet.isEmpty && !byMonthSet.contains(info.mmask[i]) { drop = true }
            if let wnomask = info.wnomask, wnomask[i] == 0 { drop = true }
            if let nwdaymask = info.nwdaymask {
                // Ordinal BYDAY (MONTHLY/YEARLY): BYDAY values are
                // alternatives, so a day matches an ordinal weekday or a
                // plain one. (The reference intersects the two instead.)
                if nwdaymask[i] == 0 && !plainWeekdaySet.contains(info.wdaymask[i]) { drop = true }
            } else if hasAnyByDay && !byWeekdaySet.contains(info.wdaymask[i]) {
                drop = true
            }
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
    func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return r < 0 ? q - 1 : q
    }

    /// Floored modulo (Python `%` semantics): always non-negative for a
    /// positive modulus. Needed to mirror the reference's ordinal-weekday
    /// mask arithmetic, which relies on Python's non-negative `%`.
    func flooredMod(_ a: Int, _ b: Int) -> Int {
        let r = a % b
        return r < 0 ? r + b : r
    }

    /// Normalizes a (year, month, day) cursor after a day offset, carrying
    /// overflow into the month and year.
    func normalizeCursor(_ year: inout Int, _ month: inout Int, _ day: inout Int) {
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
