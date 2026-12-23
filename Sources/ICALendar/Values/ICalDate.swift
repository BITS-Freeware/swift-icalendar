/// A calendar date: `YYYYMMDD` (RFC 5545 section 3.3.4).
public struct ICalDate: Sendable, Equatable, Comparable, Hashable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Makes a date from its parts. They aren't checked: see `isValid`.
    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Whether this is a day of the Gregorian calendar that iCalendar can
    /// write (the years 0000 to 9999).
    public var isValid: Bool {
        (0...9999).contains(year) && (1...12).contains(month)
            && (1...Gregorian.daysInMonth(year: year, month: month)).contains(day)
    }

    public static func < (l: ICalDate, r: ICalDate) -> Bool {
        (l.year, l.month, l.day) < (r.year, r.month, r.day)
    }

    public var description: String { Self.serialize(year: year, month: month, day: day) }

    public static func serialize(year: Int, month: Int, day: Int) -> String {
        ASCII.padded(year, 4) + ASCII.padded(month, 2) + ASCII.padded(day, 2)
    }

    /// Parses `YYYYMMDD`. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalDate? {
        parse(Array(text.utf8)[...])
    }

    static func parse(_ bytes: ArraySlice<UInt8>) -> ICalDate? {
        guard bytes.count == 8,
              let year = ASCII.number(bytes.prefix(4)),
              let month = ASCII.number(bytes.dropFirst(4).prefix(2)),
              let day = ASCII.number(bytes.suffix(2)) else { return nil }
        let date = ICalDate(year: year, month: month, day: day)
        return date.isValid ? date : nil
    }
}

/// A calendar time: `HHMMSS` (RFC 5545 section 3.3.12).
public struct ICalTime: Sendable, Equatable, Comparable, Hashable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int
    /// The second, 0 to 60. 60 is a positive leap second; where a time is
    /// turned into an instant it counts as 59, as RFC 5545 asks.
    public let second: Int

    /// Makes a time from its parts. They aren't checked: see `isValid`.
    public init(hour: Int, minute: Int, second: Int) {
        self.hour = hour
        self.minute = minute
        self.second = second
    }

    /// Whether every part is within its range.
    public var isValid: Bool {
        (0...23).contains(hour) && (0...59).contains(minute) && (0...60).contains(second)
    }

    /// Chronological ordering by wall-clock components.
    public static func < (l: ICalTime, r: ICalTime) -> Bool {
        (l.hour, l.minute, l.second) < (r.hour, r.minute, r.second)
    }

    /// The time `seconds` later, wrapping around midnight (the date is
    /// handled separately by the caller).
    public func addingSeconds(_ seconds: Int) -> ICalTime {
        let t = ((secondOfDay + seconds % 86_400) % 86_400 + 86_400) % 86_400
        return ICalTime(hour: t / 3600, minute: (t % 3600) / 60, second: t % 60)
    }

    /// Seconds since midnight, with a leap second taken as the one before.
    var secondOfDay: Int { hour * 3600 + minute * 60 + min(second, 59) }

    public var description: String {
        ASCII.padded(hour, 2) + ASCII.padded(minute, 2) + ASCII.padded(second, 2)
    }

    /// Parses `HHMMSS`. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalTime? {
        parse(Array(text.utf8)[...])
    }

    static func parse(_ bytes: ArraySlice<UInt8>) -> ICalTime? {
        guard bytes.count == 6,
              let hour = ASCII.number(bytes.prefix(2)),
              let minute = ASCII.number(bytes.dropFirst(2).prefix(2)),
              let second = ASCII.number(bytes.suffix(2)) else { return nil }
        let time = ICalTime(hour: hour, minute: minute, second: second)
        return time.isValid ? time : nil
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
/// (RFC 5545 section 3.3.5). A `TZID` parameter (not stored here) makes a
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

    /// Whether the date and the time are both valid.
    public var isValid: Bool { date.isValid && time.isValid }

    /// Chronological ordering by wall-clock components (kind is ignored).
    public static func < (l: ICalDateTime, r: ICalDateTime) -> Bool {
        l.date == r.date ? l.time < r.time : l.date < r.date
    }

    public var description: String {
        date.description + "T" + time.description + (kind == .utc ? "Z" : "")
    }

    /// Parses `YYYYMMDDTHHMMSS` with an optional trailing `Z`.
    public static func parse(_ text: String) -> ICalDateTime? {
        var bytes = Array(text.utf8)[...]
        let isUTC = bytes.last == UInt8(ascii: "Z")
        if isUTC { bytes.removeLast() }
        guard bytes.count == 15, bytes[8] == UInt8(ascii: "T"),
              let date = ICalDate.parse(bytes[..<8]),
              let time = ICalTime.parse(bytes[9...]) else { return nil }
        return ICalDateTime(date: date, time: time, kind: isUTC ? .utc : .floating)
    }

    /// Seconds from 1970-01-01T00:00:00 on the same clock.
    var wallSeconds: Int {
        Gregorian.epochDays(year: date.year, month: date.month, day: date.day) * 86_400 + time.secondOfDay
    }

    /// The date-time that is `wallSeconds` after 1970-01-01T00:00:00.
    init(wallSeconds: Int, kind: ICalDateTimeKind) {
        let second = (wallSeconds % 86_400 + 86_400) % 86_400
        self.init(date: Gregorian.date(epochDays: (wallSeconds - second) / 86_400),
                  time: ICalTime(hour: second / 3600, minute: second % 3600 / 60, second: second % 60), kind: kind)
    }
}
