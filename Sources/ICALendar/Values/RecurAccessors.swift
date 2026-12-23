/// Typed accessors for the parts of a recurrence rule. These read the raw
/// `parts` and return parsed, validated values with RFC 5545 defaults.
extension Recur {
    /// A parsed BYDAY value: an optional ordinal (e.g. `1`, `-1`) and a
    /// weekday (0 = Sunday ... 6 = Saturday).
    public struct ByDay: Equatable, Sendable, CustomStringConvertible {
        public let ordinal: Int?
        public let weekday: Int
        public init(ordinal: Int?, weekday: Int) {
            self.ordinal = ordinal
            self.weekday = weekday
        }

        /// The value as it is in a rule, such as `MO` or `-1FR`.
        public var description: String {
            let codes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
            return (ordinal.map(String.init) ?? "") + (codes.indices.contains(weekday) ? codes[weekday] : "")
        }
    }

    /// The part with the given name, if present.
    func part(_ name: String) -> Part? {
        parts.first { ASCII.sameName($0.name, name) }
    }

    func hasPart(_ name: String) -> Bool { part(name) != nil }

    /// The numbers of a part, in rule order. An invalid one is left out.
    private func numbers(_ name: String) -> [Int] {
        part(name)?.values.compactMap(Self.number) ?? []
    }

    /// A number with an optional sign.
    static func number(_ text: String) -> Int? {
        let bytes = text.utf8
        let isNegative = bytes.first == UInt8(ascii: "-")
        let digits = isNegative || bytes.first == UInt8(ascii: "+") ? bytes.dropFirst() : bytes[...]
        return ASCII.number(digits).map { isNegative ? -$0 : $0 }
    }

    /// INTERVAL (default 1).
    public var interval: Int {
        numbers("INTERVAL").first ?? 1
    }

    /// COUNT, if present.
    public var count: Int? {
        numbers("COUNT").first
    }

    /// UNTIL, if present: the last moment that is still within the rule. A
    /// DATE, which goes with an all-day DTSTART, is the end of that day.
    public var until: ICalDateTime? {
        guard let text = part("UNTIL")?.values.first else { return nil }
        return ICalDateTime.parse(text) ?? ICalDate.parse(text).map {
            ICalDateTime(date: $0, time: ICalTime(hour: 23, minute: 59, second: 59), kind: .floating)
        }
    }

    /// WKST as a weekday index (0 = Sunday ... 6 = Saturday). Default Monday.
    public var wkst: Int {
        part("WKST")?.values.first.flatMap(Self.weekdayIndex) ?? 1
    }

    /// BYMONTH values (1...12), in rule order.
    public var byMonth: [Int] {
        numbers("BYMONTH")
    }

    /// BYWEEKNO values, in rule order. Negative values count from the end of the
    /// year (e.g. -1 = last week).
    public var byWeekNo: [Int] {
        numbers("BYWEEKNO")
    }

    /// BYYEARDAY values, in rule order. Negative values count from the end
    /// of the year (e.g. -1 = last day).
    public var byYearDay: [Int] {
        numbers("BYYEARDAY")
    }

    /// BYMONTHDAY values, in rule order. Negative values count from the end
    /// of the month (e.g. -1 = last day).
    public var byMonthDay: [Int] {
        numbers("BYMONTHDAY")
    }

    /// BYDAY values, parsed. Invalid tokens are dropped. `BYWEEKDAY` is
    /// accepted as an alias for `BYDAY` (python-dateutil compatibility).
    public var byDay: [ByDay] {
        let values = part("BYDAY")?.values ?? part("BYWEEKDAY")?.values
        guard let values = values else { return [] }
        var out: [ByDay] = []
        for v in values {
            if let bd = Self.parseByDay(v) { out.append(bd) }
        }
        return out
    }

    /// BYHOUR values (0...23), in rule order.
    public var byHour: [Int] {
        numbers("BYHOUR")
    }

    /// BYMINUTE values (0...59), in rule order.
    public var byMinute: [Int] {
        numbers("BYMINUTE")
    }

    /// BYSECOND values (0...60), in rule order.
    public var bySecond: [Int] {
        numbers("BYSECOND")
    }

    /// BYSETPOS values, in rule order. Positive counts from the start of the
    /// set, negative from the end.
    public var bySetPos: [Int] {
        numbers("BYSETPOS")
    }

    /// Whether the rule has any sub-daily BY* part (BYHOUR/BYMINUTE/BYSECOND).
    public var hasSubDailyBy: Bool {
        !byHour.isEmpty || !byMinute.isEmpty || !bySecond.isEmpty
    }

    /// Parses a single BYDAY token such as `MO`, `1MO`, `+1MO`, `-1FR`,
    /// `20MO`. Returns nil for invalid tokens.
    static func parseByDay(_ token: String) -> ByDay? {
        let bytes = Array(token.utf8)
        guard bytes.count >= 2, let weekday = weekdayIndex(String(decoding: bytes.suffix(2), as: UTF8.self)) else {
            return nil
        }
        guard bytes.count > 2 else { return ByDay(ordinal: nil, weekday: weekday) }
        // RFC 5545: the ordinal is 1...53, with an optional sign.
        guard let ordinal = number(String(decoding: bytes.dropLast(2), as: UTF8.self)),
              (1...53).contains(ordinal) || (-53 ... -1).contains(ordinal) else { return nil }
        return ByDay(ordinal: ordinal, weekday: weekday)
    }

    /// Maps a two-letter weekday code to 0 = Sunday ... 6 = Saturday.
    static func weekdayIndex(_ s: String) -> Int? {
        switch ASCII.uppercased(s) {
        case "SU": return 0
        case "MO": return 1
        case "TU": return 2
        case "WE": return 3
        case "TH": return 4
        case "FR": return 5
        case "SA": return 6
        default: return nil
        }
    }
}
