/// Typed accessors for the parts of a recurrence rule. These read the raw
/// `parts` and return parsed, validated values with RFC 5545 defaults.
extension Recur {
    /// A parsed BYDAY value: an optional ordinal (e.g. `1`, `-1`) and a
    /// weekday (0 = Sunday ... 6 = Saturday).
    public struct ByDay: Equatable, Sendable {
        public let ordinal: Int?
        public let weekday: Int
        public init(ordinal: Int?, weekday: Int) {
            self.ordinal = ordinal
            self.weekday = weekday
        }
    }

    /// INTERVAL (default 1).
    public var interval: Int {
        part("INTERVAL")?.values.first.flatMap { Int($0) } ?? 1
    }

    /// COUNT, if present.
    public var count: Int? {
        part("COUNT")?.values.first.flatMap { Int($0) }
    }

    /// UNTIL, if present.
    public var until: ICalDateTime? {
        part("UNTIL")?.values.first.flatMap { ICalDateTime.parse($0) }
    }

    /// WKST as a weekday index (0 = Sunday ... 6 = Saturday). Default Monday.
    public var wkst: Int {
        guard let v = part("WKST")?.values.first, v.count == 2 else { return 1 }
        return Self.weekdayIndex(v) ?? 1
    }

    /// BYMONTH values (1...12), in rule order.
    public var byMonth: [Int] {
        part("BYMONTH")?.values.compactMap { Int($0) } ?? []
    }

    /// BYWEEKNO values (1...53), in rule order.
    public var byWeekNo: [Int] {
        part("BYWEEKNO")?.values.compactMap { Int($0) } ?? []
    }

    /// BYYEARDAY values, in rule order. Negative values count from the end
    /// of the year (e.g. -1 = last day).
    public var byYearDay: [Int] {
        part("BYYEARDAY")?.values.compactMap { Int($0) } ?? []
    }

    /// BYMONTHDAY values, in rule order. Negative values count from the end
    /// of the month (e.g. -1 = last day).
    public var byMonthDay: [Int] {
        part("BYMONTHDAY")?.values.compactMap { Int($0) } ?? []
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
        part("BYHOUR")?.values.compactMap { Int($0) } ?? []
    }

    /// BYMINUTE values (0...59), in rule order.
    public var byMinute: [Int] {
        part("BYMINUTE")?.values.compactMap { Int($0) } ?? []
    }

    /// BYSECOND values (0...59), in rule order.
    public var bySecond: [Int] {
        part("BYSECOND")?.values.compactMap { Int($0) } ?? []
    }

    /// BYSETPOS values, in rule order. Positive counts from the start of the
    /// set, negative from the end.
    public var bySetPos: [Int] {
        part("BYSETPOS")?.values.compactMap { Int($0) } ?? []
    }

    /// Whether the rule has any sub-daily BY* part (BYHOUR/BYMINUTE/BYSECOND).
    public var hasSubDailyBy: Bool {
        !byHour.isEmpty || !byMinute.isEmpty || !bySecond.isEmpty
    }

    /// Parses a single BYDAY token such as `MO`, `1MO`, `+1MO`, `-1FR`,
    /// `20MO`. Returns nil for invalid tokens.
    static func parseByDay(_ token: String) -> ByDay? {
        var s = token
        var negative = false
        var signed = false
        if s.hasPrefix("-") || s.hasPrefix("+") {
            signed = true
            negative = s.hasPrefix("-")
            s = String(s.dropFirst())
        }
        var digits = ""
        while let f = s.first, f.isASCII, f.isNumber {
            digits.append(f)
            s = String(s.dropFirst())
        }
        var ordinal: Int?
        // A sign needs an ordinal after it (RFC 5545 `weekdaynum`).
        if signed && digits.isEmpty { return nil }
        if !digits.isEmpty {
            // RFC 5545: the ordinal is 1...53 (a sign is allowed); anything
            // else (zero, out of range, too many digits) is invalid.
            guard digits.count <= 3, let n = Int(digits), (1...53).contains(n) else { return nil }
            ordinal = negative ? -n : n
        }
        guard s.count == 2, let wd = weekdayIndex(s) else { return nil }
        return ByDay(ordinal: ordinal, weekday: wd)
    }

    /// Maps a two-letter weekday code to 0 = Sunday ... 6 = Saturday.
    static func weekdayIndex(_ s: String) -> Int? {
        switch s.uppercased() {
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
