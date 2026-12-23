/// The days of a year and of the seven days after it, which a week that
/// begins in the year can reach. Days are numbered from 0 = January 1.
struct YearDays: Sendable {
    let year: Int
    let length: Int
    let nextLength: Int
    /// The month, the day of the month, and the length of the month.
    private(set) var months: [Int] = []
    private(set) var days: [Int] = []
    private(set) var monthLengths: [Int] = []
    /// January 1, in days since 1970, and its weekday.
    let firstDay: Int
    let firstWeekday: Int
    /// The first day of each month, and of the next year.
    private(set) var monthStarts: [Int] = []
    /// The days in the weeks of BYWEEKNO, or `nil` without that part.
    private(set) var weekDays: [Bool]?

    init(year: Int, rule: ResolvedRule) {
        self.year = year
        length = Gregorian.isLeap(year) ? 366 : 365
        nextLength = Gregorian.isLeap(year + 1) ? 366 : 365
        firstDay = Gregorian.epochDays(year: year, month: 1, day: 1)
        firstWeekday = Gregorian.dayOfWeek(year: year, month: 1, day: 1)
        months.reserveCapacity(length + 7)
        days.reserveCapacity(length + 7)
        monthLengths.reserveCapacity(length + 7)
        for month in 1...12 {
            let count = Gregorian.daysInMonth(year: year, month: month)
            monthStarts.append(days.count)
            for day in 1...count { append(month: month, day: day, of: count) }
        }
        monthStarts.append(days.count)
        for day in 1...7 { append(month: 1, day: day, of: 31) }
        if !rule.byWeekNo.isEmpty { weekDays = selectWeeks(rule) }
    }

    private mutating func append(month: Int, day: Int, of count: Int) {
        months.append(month)
        days.append(day)
        monthLengths.append(count)
    }

    func weekday(_ day: Int) -> Int { (firstWeekday + day) % 7 }

    func date(_ day: Int) -> ICalDate {
        ICalDate(year: day < length ? year : year + 1, month: months[day], day: days[day])
    }

    /// Whether every BY* part but BYDAY allows a day.
    func allows(_ day: Int, _ rule: ResolvedRule) -> Bool {
        rule.months.allows(months[day])
            && (weekDays?[day] ?? true)
            && rule.allowsMonthDay(days[day], of: monthLengths[day])
            && (day < length ? rule.allowsYearDay(day + 1, of: length)
                : rule.allowsYearDay(day - length + 1, of: nextLength))
    }

    /// Marks the days of the weeks of BYWEEKNO. Week 1 is the first with at
    /// least four days in the year, and a week begins on WKST.
    private func selectWeeks(_ rule: ResolvedRule) -> [Bool] {
        var marked = [Bool](repeating: false, count: length + 7)
        /// The first day of week 1, which can be before January 1, and the
        /// number of weeks.
        func weeks(firstWeekday: Int, length: Int) -> (start: Int, count: Int) {
            let toWeekStart = (rule.wkst - firstWeekday + 7) % 7
            let start = toWeekStart >= 4 ? toWeekStart - 7 : toWeekStart
            // The next year's week 1 begins within four days of its first.
            return (start, (length - start + 3) / 7)
        }
        let these = weeks(firstWeekday: firstWeekday, length: length)
        func mark(_ start: Int) {
            for day in max(0, start)..<min(length + 7, max(0, start + 7)) { marked[day] = true }
        }
        for number in rule.byWeekNo {
            let week = number > 0 ? number : these.count + number + 1
            if (1...these.count).contains(week) { mark(these.start + (week - 1) * 7) }
        }
        // The last days of the year can be in week 1 of the next, and the
        // first days in the last week of the year before.
        let next = these.start + these.count * 7
        if rule.byWeekNo.contains(1) { mark(next) }
        if these.start > 0 {
            let last = Gregorian.isLeap(year - 1) ? 366 : 365
            let before = weeks(firstWeekday: ((firstWeekday - last) % 7 + 7) % 7, length: last)
            if rule.byWeekNo.contains(-1) || rule.byWeekNo.contains(before.count) { mark(these.start - 7) }
        }
        return marked
    }

    /// The days that an ordinal BYDAY value selects, such as the last Friday
    /// of the month or the 20th Monday of the year. Each range is a month or
    /// the year. An ordinal that a range doesn't reach selects nothing.
    func ordinalDays(_ rule: ResolvedRule, in ranges: [Range<Int>]) -> Set<Int> {
        var result: Set<Int> = []
        for range in ranges {
            for (weekday, ordinal) in rule.ordinals {
                let day: Int
                if ordinal > 0 {
                    day = range.lowerBound + (weekday - self.weekday(range.lowerBound) + 7) % 7 + (ordinal - 1) * 7
                } else {
                    let last = range.upperBound - 1
                    day = last - (self.weekday(last) - weekday + 7) % 7 + (ordinal + 1) * 7
                }
                if range.contains(day) { result.insert(day) }
            }
        }
        return result
    }
}
