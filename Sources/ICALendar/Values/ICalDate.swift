/// A calendar date: `YYYYMMDD` (RFC 5545 3.3.4).
public struct ICalDate: Sendable, Equatable, Comparable, Hashable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (l: ICalDate, r: ICalDate) -> Bool {
        (l.year, l.month, l.day) < (r.year, r.month, r.day)
    }

    public var description: String { Self.serialize(year: year, month: month, day: day) }

    public static func serialize(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d%02d%02d", year, month, day)
    }

    /// Parses `YYYYMMDD`. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalDate? {
        guard text.count == 8 else { return nil }
        var it = text.makeIterator()
        func digits(_ n: Int) -> Int? {
            var v = 0
            for _ in 0..<n {
                guard let c = it.next(), c.isASCII, c.isNumber, let n = c.wholeNumberValue else { return nil }
                v = v * 10 + n
            }
            return v
        }
        guard let y = digits(4), let m = digits(2), let d = digits(2) else { return nil }
        guard (1...12).contains(m) else { return nil }
        let maxDay: Int
        switch m {
        case 1, 3, 5, 7, 8, 10, 12: maxDay = 31
        case 4, 6, 9, 11: maxDay = 30
        default:
            let leap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
            maxDay = leap ? 29 : 28
        }
        guard (1...maxDay).contains(d) else { return nil }
        return ICalDate(year: y, month: m, day: d)
    }
}

/// A calendar time: `HHMMSS` (RFC 5545 3.3.6).
public struct ICalTime: Sendable, Equatable, Comparable, Hashable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int
    public let second: Int

    public init(hour: Int, minute: Int, second: Int) {
        self.hour = hour
        self.minute = minute
        self.second = second
    }

    /// Chronological ordering by wall-clock components.
    public static func < (l: ICalTime, r: ICalTime) -> Bool {
        (l.hour, l.minute, l.second) < (r.hour, r.minute, r.second)
    }

    /// The time `seconds` later, wrapping around midnight (the date is
    /// handled separately by the caller).
    public func addingSeconds(_ seconds: Int) -> ICalTime {
        let total = ((hour * 3600 + minute * 60 + second) + seconds) % 86400
        let t = (total + 86400) % 86400
        return ICalTime(hour: t / 3600, minute: (t % 3600) / 60, second: t % 60)
    }

    public var description: String {
        String(format: "%02d%02d%02d", hour, minute, second)
    }

    /// Parses `HHMMSS`. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalTime? {
        guard text.count == 6 else { return nil }
        let s = Array(text)
        guard s.allSatisfy({ $0.isASCII && $0.isNumber }),
              let h = Int(String(s[0...1])),
              let m = Int(String(s[2...3])),
              let sec = Int(String(s[4...5])) else { return nil }
        guard h <= 23, m <= 59, sec <= 59 else { return nil }
        return ICalTime(hour: h, minute: m, second: sec)
    }
}

/// How a DATE-TIME is anchored to a time zone.
public enum ICalDateTimeKind: Sendable, Equatable, Hashable {
    /// A floating time: no time zone, local to wherever it is used.
    case floating
    /// A UTC time: serialized with a trailing `Z`.
    case utc
}

/// A calendar date-time: `YYYYMMDDTHHMMSS` with an optional trailing `Z`
/// (RFC 5545 3.3.5). A `TZID` parameter (not stored here) makes a
/// non-`Z` value a time in that zone.
public struct ICalDateTime: Sendable, Equatable, Comparable, Hashable, CustomStringConvertible {
    public let date: ICalDate
    public let time: ICalTime
    public let kind: ICalDateTimeKind

    public init(date: ICalDate, time: ICalTime, kind: ICalDateTimeKind) {
        self.date = date
        self.time = time
        self.kind = kind
    }

    /// Chronological ordering by wall-clock components (kind is ignored).
    public static func < (l: ICalDateTime, r: ICalDateTime) -> Bool {
        l.key < r.key
    }

    fileprivate var key: (Int, Int, Int, Int, Int, Int) {
        (date.year, date.month, date.day, time.hour, time.minute, time.second)
    }

    public var description: String {
        date.description + "T" + time.description + (kind == .utc ? "Z" : "")
    }

    /// Parses `YYYYMMDDTHHMMSS` with an optional trailing `Z`.
    public static func parse(_ text: String) -> ICalDateTime? {
        var body = text
        var kind = ICalDateTimeKind.floating
        if body.hasSuffix("Z") {
            kind = .utc
            body = String(body.dropLast())
        }
        let c = Array(body)
        guard c.count == 15, c[8] == "T" else { return nil }
        guard let d = ICalDate.parse(String(c[0..<8])),
              let t = ICalTime.parse(String(c[9...]))
        else { return nil }
        return ICalDateTime(date: d, time: t, kind: kind)
    }
}
