// Shared helpers for RecurrenceEngine.

extension RecurrenceEngine {

    /// INTERVAL clamped to `1...maxInterval`. A non-positive interval would
    /// never advance, and an enormous one would overflow the date arithmetic;
    /// intervals this large cannot produce a second occurrence in the
    /// supported year range anyway.
    func r_interval() -> Int { min(max(1, rule.interval), Self.maxInterval) }

    static var maxInterval: Int { 100_000 }

    /// The DTSTART's month/day advanced by `months` months.
    func addMonths(_ year: Int, _ month: Int, _ months: Int) -> (Int, Int) {
        let total = (year * 12 + (month - 1)) + months
        let y = total / 12
        let m = total % 12 + 1
        return (y, m)
    }

    /// The months of a year, restricted to BYMONTH when present.
    func monthsInYear(_ year: Int) -> [Int] {
        let byMonth = rule.byMonth
        if byMonth.isEmpty { return Array(1...12) }
        return byMonth.sorted()
    }

    /// Resolves a (possibly negative) month-day to a real date, or nil.
    func resolveMonthDay(_ year: Int, _ month: Int, _ md: Int) -> ICalDate? {
        let dim = Gregorian.daysInMonth(year: year, month: month)
        let day = md > 0 ? md : (dim + md + 1)
        guard day >= 1, day <= dim else { return nil }
        return ICalDate(year: year, month: month, day: day)
    }

    /// Resolves a (possibly negative) year-day to a real date, or nil.
    func resolveYearDay(_ year: Int, _ yd: Int) -> ICalDate? {
        let daysInYear = Gregorian.isLeap(year) ? 366 : 365
        let doy = yd > 0 ? yd : (daysInYear + yd + 1)
        return Gregorian.date(forDayOfYear: year, dayOfYear: doy)
    }

    /// The `ordinal`-th (1-based, or from the end when negative) weekday in a
    /// month, or nil if it does not exist.
    func ordinalWeekdayInMonth(_ year: Int, _ month: Int,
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
    func ordinalWeekdayInYear(_ year: Int, _ ordinal: Int, _ weekday: Int) -> ICalDate? {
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
    func clampDay(_ year: Int, _ month: Int, _ day: Int) -> ICalDate {
        let dim = Gregorian.daysInMonth(year: year, month: month)
        return ICalDate(year: year, month: month, day: min(day, dim))
    }

    /// The UNTIL value expressed in the expansion's local space.
    func untilLocal(_ until: ICalDateTime) -> ICalDateTime {
        if until.kind == .utc, let z = zone {
            let local = z.local(fromUTC: foundationDate(until))
            return ICalDateTime(date: local.date, time: local.time, kind: .floating)
        }
        return ICalDateTime(date: until.date, time: until.time, kind: .floating)
    }

    /// Builds an occurrence from a local wall-clock date-time.
    func makeOccurrence(_ local: ICalDateTime) -> Occurrence {
        if let z = zone {
            let utc = icalDateTimeUTC(z.utc(fromLocal: local))
            return Occurrence(local: local, utc: utc)
        }
        return Occurrence(local: local, utc: nil)
    }
}
