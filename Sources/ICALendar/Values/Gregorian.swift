/// Pure Gregorian date math. No Foundation `Calendar`, so the results are
/// identical on every platform and every run. Used by the recurrence engine
/// (M5) and the time-zone transition table (M4).
public enum Gregorian {
    /// Days in the given month of the given (proleptic Gregorian) year.
    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default: return isLeap(year) ? 29 : 28
        }
    }

    /// Whether the year is a leap year (proleptic Gregorian).
    public static func isLeap(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    /// Day of week for a Gregorian date: 0 = Sunday ... 6 = Saturday.
    /// Uses the days-from-civil (Hinnant) formula, anchored at 1970-01-01
    /// (a Thursday), so the result is exact and platform-independent.
    public static func dayOfWeek(year: Int, month: Int, day: Int) -> Int {
        var y = year
        if month <= 2 { y -= 1 }
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = month + (month > 2 ? -3 : 9)
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468 // days since 1970-01-01
        // 1970-01-01 was a Thursday; 0 = Sunday. Floored modulo: `days` is
        // negative before 1970.
        return ((days + 4) % 7 + 7) % 7
    }

    /// The ordinal day of the year (1...365/366) for a Gregorian date.
    public static func dayOfYear(year: Int, month: Int, day: Int) -> Int {
        var total = day
        for m in 1..<month { total += daysInMonth(year: year, month: m) }
        return total
    }

    /// The date for the given ordinal day of the year (1...365/366).
    /// Returns nil if the ordinal is out of range for the year.
    public static func date(forDayOfYear year: Int, dayOfYear: Int) -> ICalDate? {
        let daysInYear = isLeap(year) ? 366 : 365
        guard dayOfYear >= 1, dayOfYear <= daysInYear else { return nil }
        var remaining = dayOfYear
        var month = 1
        while month <= 12 {
            let dim = daysInMonth(year: year, month: month)
            if remaining <= dim { return ICalDate(year: year, month: month, day: remaining) }
            remaining -= dim
            month += 1
        }
        return nil
    }

    /// ISO 8601 week number for a Gregorian date.
    ///
    /// ISO weeks start on Monday; week 1 is the week containing the year's
    /// first Thursday. The result is in 1...53.
    public static func isoWeekNumber(year: Int, month: Int, day: Int) -> Int {
        let dow = dayOfWeek(year: year, month: month, day: day) // 0=Sun
        // ISO weekday: 1=Mon ... 7=Sun.
        let isoDow = dow == 0 ? 7 : dow
        // The Thursday of this ISO week.
        let thursdayOffset = 3 - (isoDow - 1) // days from this date to Thursday
        let thursday = addDays(year: year, month: month, day: day, days: thursdayOffset)
        // The ISO week number is the week containing that Thursday. The
        // Thursday's own day-of-year, in the Thursday's own year, gives the
        // week number directly: week 1 contains the year's first Thursday
        // (whose day-of-year is 1...7), so week = ceil(thursdayDoy / 7).
        let thursdayDoy = dayOfYear(year: thursday.year, month: thursday.month, day: thursday.day)
        return (thursdayDoy + 6) / 7
    }

    /// The ISO 8601 (year, week) pair for a Gregorian date. The ISO year is
    /// the year containing the week's Thursday (it may differ from the
    /// calendar year for early-January and late-December dates).
    public static func isoWeek(year: Int, month: Int, day: Int) -> (year: Int, week: Int) {
        let dow = dayOfWeek(year: year, month: month, day: day) // 0=Sun
        let isoDow = dow == 0 ? 7 : dow
        let thursday = addDays(year: year, month: month, day: day, days: 3 - (isoDow - 1))
        let thursdayDoy = dayOfYear(year: thursday.year, month: thursday.month, day: thursday.day)
        return (thursday.year, (thursdayDoy + 6) / 7)
    }

    /// The ISO week number of the last week of the given ISO year (52 or 53).
    /// Dec 28 always falls in the last ISO week of its ISO year.
    public static func lastISOWeek(isoYear: Int) -> Int {
        return isoWeek(year: isoYear, month: 12, day: 28).week
    }

    /// Add a (possibly negative) number of days to a Gregorian date.
    public static func addDays(year: Int, month: Int, day: Int, days: Int) -> ICalDate {
        var y = year, m = month, d = day + days
        // Normalize day into the month.
        while d < 1 {
            m -= 1
            if m < 1 { m = 12; y -= 1 }
            d += daysInMonth(year: y, month: m)
        }
        while d > daysInMonth(year: y, month: m) {
            d -= daysInMonth(year: y, month: m)
            m += 1
            if m > 12 { m = 1; y += 1 }
        }
        return ICalDate(year: y, month: m, day: d)
    }

    /// The Monday of the week containing the given date, where the week starts
    /// on `weekStart` (0 = Sunday ... 6 = Saturday).
    public static func weekStart(year: Int, month: Int, day: Int, weekStart: Int) -> ICalDate {
        let dow = dayOfWeek(year: year, month: month, day: day)
        let delta = (dow - weekStart + 7) % 7
        return addDays(year: year, month: month, day: day, days: -delta)
    }
}
