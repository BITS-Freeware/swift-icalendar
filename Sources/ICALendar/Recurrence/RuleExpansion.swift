/// Walks a rule on the wall clock, one FREQ period after the other.
///
/// Every period has a list of days, which the BY* parts filter, and a list of
/// times. The two together are the candidates of the period, in order, and
/// BYSETPOS selects from them. The candidates are never written out: a rule
/// of a few hundred bytes can have 31 million of them in a year.
struct RuleExpansion {
    let rule: ResolvedRule
    let start: ICalDateTime
    /// Set when the search stopped before it could tell if there are more.
    private(set) var gaveUp = false

    private var isDone = false
    /// The number of the period, in units of FREQ: years since 0, months
    /// since 0000-01, or days, hours, minutes, or seconds since 1970. For
    /// WEEKLY, the first day of the week.
    private var period: Int
    private var year: YearDays
    /// The days of the period (see `YearDays`) and the times of each.
    private var days: [Int] = []
    private var times: [ICalTime]
    /// The places in `days` x `times` that BYSETPOS selects, in order.
    private var places: [Int]?
    /// The place of the next candidate, and how many there are.
    private var index = 0
    private var count = 0

    /// The steps to look at for one occurrence. A slower rule than HOURLY
    /// needs no more than the periods in 400 years, after which the calendar
    /// repeats; others can take longer to come around.
    private static let maxSteps = 500_000

    init(rule: ResolvedRule, start: ICalDateTime) {
        self.rule = rule
        self.start = start
        times = rule.times
        let date = start.date
        let day = Gregorian.epochDays(year: date.year, month: date.month, day: date.day)
        switch rule.freq {
        case .yearly: period = date.year
        case .monthly: period = date.year * 12 + date.month - 1
        case .weekly:
            let weekday = Gregorian.dayOfWeek(year: date.year, month: date.month, day: date.day)
            period = day - (weekday - rule.wkst + 7) % 7
        case .daily: period = day
        case .hourly: period = day * 24 + start.time.hour
        case .minutely: period = day * 1440 + start.time.hour * 60 + start.time.minute
        case .secondly: period = day * 86_400 + start.time.secondOfDay
        }
        year = YearDays(year: date.year, rule: rule)
        load()
        // The first period can begin before DTSTART.
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if candidate(middle) < start { low = middle + 1 } else { high = middle }
        }
        index = low
    }

    /// The next wall-clock time that the rule selects, from DTSTART on.
    mutating func next() -> ICalDateTime? {
        var steps = 0
        while !isDone {
            if index < count {
                let result = candidate(index)
                index += 1
                if result.date.year > RecurrenceEngine.maxYear || rule.until.map({ result > $0 }) == true { break }
                return result
            }
            if steps >= periodsToTry {
                gaveUp = rule.freq.isSubDaily
                break
            }
            steps += 1
            advance()
        }
        isDone = true
        return nil
    }

    private var periodsToTry: Int {
        switch rule.freq {
        case .yearly: return 400
        case .monthly: return 4800
        case .weekly: return 20_871
        case .daily: return 146_097
        default: return Self.maxSteps
        }
    }

    // MARK: - Candidates

    private func candidate(_ index: Int) -> ICalDateTime {
        let place = places?[index] ?? index
        return ICalDateTime(date: year.date(days[place / times.count]), time: times[place % times.count],
                            kind: .floating)
    }

    /// Loads the candidates of `period`.
    private mutating func load() {
        index = 0
        count = 0
        days = daysOfPeriod()
        guard !days.isEmpty else { return }
        if rule.freq.isSubDaily { times = timesOfPeriod() }
        let all = days.count * times.count
        places = rule.bySetPos.isEmpty ? nil : rule.selectedPlaces(of: all)
        count = places?.count ?? all
    }

    /// The days of the period that every BY* part allows.
    private mutating func daysOfPeriod() -> [Int] {
        let range: Range<Int>
        var ordinalRanges: [Range<Int>] = []
        switch rule.freq {
        case .yearly:
            move(toYear: period)
            range = 0..<year.length
            ordinalRanges = rule.byMonth.isEmpty
                ? [range] : rule.byMonth.map { year.monthStarts[$0 - 1]..<year.monthStarts[$0] }
        case .monthly:
            move(toYear: period / 12)
            range = year.monthStarts[period % 12]..<year.monthStarts[period % 12 + 1]
            ordinalRanges = [range]
        default:
            let day = rule.freq == .weekly || rule.freq == .daily ? period : period.flooredDivision(by: unitsPerDay)
            if !(0..<year.length).contains(day - year.firstDay) { move(toYear: Gregorian.date(epochDays: day).year) }
            let first = day - year.firstDay
            range = first..<(rule.freq == .weekly ? first + 7 : first + 1)
        }
        let ordinalDays = rule.ordinals.isEmpty || ordinalRanges.isEmpty
            ? nil : year.ordinalDays(rule, in: ordinalRanges)
        return range.filter { year.allows($0, rule) && allowsWeekday($0, ordinalDays) }
    }

    private mutating func move(toYear number: Int) {
        if number != year.year { year = YearDays(year: number, rule: rule) }
    }

    /// BYDAY values are alternatives, so a day matches one with an ordinal
    /// or a plain one. An ordinal means nothing below MONTHLY; the weekday
    /// alone counts there.
    private func allowsWeekday(_ day: Int, _ ordinalDays: Set<Int>?) -> Bool {
        let weekday = year.weekday(day)
        guard let ordinalDays else { return rule.weekdays.allows(weekday) }
        return ordinalDays.contains(day) || rule.plainWeekdays.contains(weekday)
    }

    // MARK: - Periods

    private var unitsPerDay: Int {
        switch rule.freq {
        case .hourly: return 24
        case .minutely: return 1440
        case .secondly: return 86_400
        default: return 1
        }
    }

    /// Moves on to the next period that INTERVAL allows and loads it.
    private mutating func advance() {
        period += rule.interval * (rule.freq == .weekly ? 7 : 1)
        if period > lastPeriod {
            isDone = true
            return
        }
        load()
        guard rule.freq.isSubDaily, count == 0 else { return }
        // Stop just before the next day, hour, or minute that could match, on
        // a step of INTERVAL, so the steps in between needn't be tried.
        let unit = unitToSkip()
        let end = (period.flooredDivision(by: unit) + 1) * unit
        period += (end - period - 1) / rule.interval * rule.interval
    }

    /// The last period that begins by the end of `RecurrenceEngine.maxYear`.
    private var lastPeriod: Int {
        let end = RecurrenceEngine.maxYear + 1
        switch rule.freq {
        case .yearly: return end - 1
        case .monthly: return end * 12 - 1
        default: return Gregorian.epochDays(year: end, month: 1, day: 1) * unitsPerDay - 1
        }
    }

    /// The hour, minute, and second of a sub-daily period. A part that is
    /// smaller than FREQ is 0.
    private var clock: (hour: Int, minute: Int, second: Int) {
        let units = period - period.flooredDivision(by: unitsPerDay) * unitsPerDay
        let seconds = units * (86_400 / unitsPerDay)
        return (seconds / 3600, seconds % 3600 / 60, seconds % 60)
    }

    /// The times of a sub-daily period. The parts for its own unit and the
    /// larger ones limit; those for smaller units expand.
    private func timesOfPeriod() -> [ICalTime] {
        let (hour, minute, second) = clock
        guard rule.hours.allows(hour) else { return [] }
        if rule.freq == .hourly {
            return rule.minuteList.flatMap { m in
                rule.secondList.map { ICalTime(hour: hour, minute: m, second: $0) }
            }
        }
        guard rule.minutes.allows(minute) else { return [] }
        if rule.freq == .minutely { return rule.secondList.map { ICalTime(hour: hour, minute: minute, second: $0) } }
        return rule.seconds.allows(second) ? [ICalTime(hour: hour, minute: minute, second: second)] : []
    }

    /// The largest unit, in periods, that a BY* part rules out as a whole
    /// from here to its end.
    private func unitToSkip() -> Int {
        if days.isEmpty { return unitsPerDay }
        let (hour, minute, _) = clock
        if !rule.hours.allows(hour) { return unitsPerDay / 24 }
        if rule.freq != .hourly, !rule.minutes.allows(minute) { return unitsPerDay / 1440 }
        return 1
    }
}

extension Recur.Freq {
    var isSubDaily: Bool { self == .hourly || self == .minutely || self == .secondly }
}

extension Int {
    /// The quotient rounded down, for a positive divisor.
    func flooredDivision(by divisor: Int) -> Int {
        self >= 0 ? self / divisor : -((-self + divisor - 1) / divisor)
    }
}
