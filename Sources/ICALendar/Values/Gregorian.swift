/// Pure Gregorian date math. No Foundation `ICalCalendar`, so the results are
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
    public static func dayOfWeek(year: Int, month: Int, day: Int) -> Int {
        // 1970-01-01 was a Thursday. Floored modulo: the count is negative
        // before 1970.
        ((epochDays(year: year, month: month, day: day) + 4) % 7 + 7) % 7
    }

    /// Days from 1970-01-01 to a date (the days-from-civil algorithm by
    /// Howard Hinnant). A day outside its month carries into the next ones.
    static func epochDays(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        return era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
    }

    /// The date that is `days` after 1970-01-01, the inverse of `epochDays`.
    static func date(epochDays days: Int) -> ICalDate {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let mp = (5 * dayOfYear + 2) / 153
        let month = mp < 10 ? mp + 3 : mp - 9
        return ICalDate(year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month: month,
                        day: dayOfYear - (153 * mp + 2) / 5 + 1)
    }

    /// The ordinal day of the year (1...365/366) for a Gregorian date.
    public static func dayOfYear(year: Int, month: Int, day: Int) -> Int {
        epochDays(year: year, month: month, day: day) - epochDays(year: year, month: 1, day: 0)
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
        date(epochDays: epochDays(year: year, month: month, day: day) + days)
    }

    /// The first day of the week containing the given date, where the week starts
    /// on `weekStart` (0 = Sunday ... 6 = Saturday).
    public static func weekStart(year: Int, month: Int, day: Int, weekStart: Int) -> ICalDate {
        let dow = dayOfWeek(year: year, month: month, day: day)
        let delta = (dow - weekStart + 7) % 7
        return addDays(year: year, month: month, day: day, days: -delta)
    }
}
