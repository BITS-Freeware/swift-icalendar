/// A rule and its DTSTART, read once and ready to expand: every list is
/// parsed, and what the rule leaves out is filled in from DTSTART.
///
/// Weekdays are 0 = Sunday ... 6 = Saturday, as in `Gregorian.dayOfWeek`.
struct ResolvedRule: Sendable {
    /// A set of small numbers, each 0 to 63. Empty means "no limit".
    struct Numbers: Sendable {
        private var bits: UInt64 = 0
        init(_ values: some Sequence<Int>) { for value in values { bits |= 1 << UInt64(value) } }
        var isEmpty: Bool { bits == 0 }
        func contains(_ value: Int) -> Bool { bits & (1 << UInt64(value)) != 0 }
        /// Whether the set is empty or has `value`.
        func allows(_ value: Int) -> Bool { bits == 0 || contains(value) }
    }

    let freq: Recur.Freq
    /// 1 to `RecurrenceEngine.maxInterval`.
    let interval: Int
    let count: Int?
    /// The last wall-clock time that is still within the rule.
    let until: ICalDateTime?
    let wkst: Int

    let byMonth: [Int]
    let byWeekNo: [Int]
    let bySetPos: [Int]
    let months: Numbers
    /// Days of the month from the start, and from the end (1 = the last).
    let monthDays: Numbers
    let monthDaysFromEnd: Numbers
    let hasMonthDays: Bool
    let yearDays: Set<Int>
    /// Every weekday of BYDAY, and those that have no ordinal.
    let weekdays: Numbers
    let plainWeekdays: Numbers
    /// The weekdays of BYDAY that have an ordinal.
    let ordinals: [(weekday: Int, ordinal: Int)]

    let hours: Numbers
    let minutes: Numbers
    let seconds: Numbers
    /// BYMINUTE and BYSECOND in order, or what DTSTART has.
    let minuteList: [Int]
    let secondList: [Int]
    /// The times of a day for DAILY and slower rules, in order.
    let times: [ICalTime]

    init(_ rule: Recur, start: ICalDateTime, until: ICalDateTime?) {
        freq = rule.freq
        // A non-positive interval would never move on, and a huge one would
        // overflow. The limit is longer than all the years there are, so a
        // larger interval leaves DTSTART alone either way.
        interval = min(max(1, rule.interval), RecurrenceEngine.maxInterval(rule.freq))
        count = rule.count
        self.until = until
        wkst = rule.wkst
        byWeekNo = rule.byWeekNo
        bySetPos = rule.bySetPos

        // As in the reference (python-dateutil), DTSTART gives the day only
        // if the rule has no part at all that selects one.
        var monthNumbers = rule.byMonth
        var dayNumbers = rule.byMonthDay
        let byDay = rule.byDay
        var weekdayNumbers = byDay.map(\.weekday)
        if rule.byWeekNo.isEmpty, rule.byYearDay.isEmpty, dayNumbers.isEmpty, byDay.isEmpty {
            switch rule.freq {
            case .yearly:
                if monthNumbers.isEmpty { monthNumbers = [start.date.month] }
                dayNumbers = [start.date.day]
            case .monthly:
                dayNumbers = [start.date.day]
            case .weekly:
                weekdayNumbers = [Gregorian.dayOfWeek(year: start.date.year, month: start.date.month,
                                                      day: start.date.day)]
            default: break
            }
        }
        byMonth = rule.byMonth
        months = Numbers(monthNumbers)
        monthDays = Numbers(dayNumbers.filter { $0 > 0 })
        monthDaysFromEnd = Numbers(dayNumbers.filter { $0 < 0 }.map { -$0 })
        hasMonthDays = !dayNumbers.isEmpty
        yearDays = Set(rule.byYearDay)
        weekdays = Numbers(weekdayNumbers)
        plainWeekdays = Numbers(byDay.filter { $0.ordinal == nil }.map(\.weekday))
        ordinals = byDay.compactMap { day in day.ordinal.map { (day.weekday, $0) } }

        // A leap second counts as the second before (RFC 5545 section 3.3.12).
        let bySecond = rule.bySecond.map { min($0, 59) }
        hours = Numbers(rule.byHour)
        minutes = Numbers(rule.byMinute)
        seconds = Numbers(bySecond)
        let hourList = rule.byHour.isEmpty ? [start.time.hour] : Set(rule.byHour).sorted()
        let minuteList = rule.byMinute.isEmpty ? [start.time.minute] : Set(rule.byMinute).sorted()
        let secondList = bySecond.isEmpty ? [start.time.second] : Set(bySecond).sorted()
        self.minuteList = minuteList
        self.secondList = secondList
        times = hourList.flatMap { hour in
            minuteList.flatMap { minute in
                secondList.map { ICalTime(hour: hour, minute: minute, second: $0) }
            }
        }
    }

    /// Whether BYMONTHDAY allows a day of a month with `length` days.
    func allowsMonthDay(_ day: Int, of length: Int) -> Bool {
        !hasMonthDays || monthDays.contains(day) || monthDaysFromEnd.contains(length - day + 1)
    }

    /// Whether BYYEARDAY allows a day (1 = January 1) of a year with
    /// `length` days.
    func allowsYearDay(_ day: Int, of length: Int) -> Bool {
        yearDays.isEmpty || yearDays.contains(day) || yearDays.contains(day - length - 1)
    }

    /// The places in a list of `count` items that BYSETPOS selects, in order.
    func selectedPlaces(of count: Int) -> [Int] {
        Set(bySetPos.map { $0 > 0 ? $0 - 1 : count + $0 }).filter { (0..<count).contains($0) }.sorted()
    }
}
