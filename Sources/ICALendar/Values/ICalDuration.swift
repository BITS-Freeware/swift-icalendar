/// A duration, such as `P15DT5H0M20S` or `-PT15M` (RFC 5545 section 3.3.6).
///
/// iCalendar has no years or months in a duration. They are read, because
/// ISO 8601 has them and some producers write them, and written back.
public struct ICalDuration: Sendable, Equatable, CustomStringConvertible {
    public var isNegative: Bool
    public var years: Int
    public var months: Int
    public var weeks: Int
    public var days: Int
    public var hours: Int
    public var minutes: Int
    public var seconds: Int

    public init(isNegative: Bool = false, years: Int = 0, months: Int = 0, weeks: Int = 0,
                days: Int = 0, hours: Int = 0, minutes: Int = 0, seconds: Int = 0) {
        self.isNegative = isNegative
        self.years = years
        self.months = months
        self.weeks = weeks
        self.days = days
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
    }

    /// The text of the duration.
    ///
    /// A zero duration is `PT0S`. Weeks can't stand next to another unit, so
    /// they are written as days if there is one, and the minutes between
    /// hours and seconds are written even if there are none.
    public var description: String {
        var s = isNegative ? "-P" : "P"
        let hasTime = hours != 0 || minutes != 0 || seconds != 0
        if years != 0 { s += "\(years)Y" }
        if months != 0 { s += "\(months)M" }
        if weeks != 0, years == 0, months == 0, days == 0, !hasTime { return s + "\(weeks)W" }
        let (weekDays, overflow) = weeks.multipliedReportingOverflow(by: 7)
        let (allDays, carry) = days.addingReportingOverflow(weekDays)
        if overflow || carry { s += "\(weeks)W" }
        let shownDays = overflow || carry ? days : allDays
        if shownDays != 0 { s += "\(shownDays)D" }
        if hasTime {
            s += "T"
            if hours != 0 { s += "\(hours)H" }
            if minutes != 0 || (hours != 0 && seconds != 0) { s += "\(minutes)M" }
            if seconds != 0 { s += "\(seconds)S" }
        } else if s.utf8.last == UInt8(ascii: "P") {
            s += "T0S"
        }
        return s
    }

    /// Whether the duration follows RFC 5545: no years or months, nothing
    /// next to weeks, and no negative parts.
    public var isStandard: Bool {
        let parts = [days, hours, minutes, seconds]
        return years == 0 && months == 0 && weeks >= 0 && parts.allSatisfy { $0 >= 0 }
            && (weeks == 0 || parts.allSatisfy { $0 == 0 })
    }

    /// Parses a duration. Returns nil for invalid input.
    ///
    /// Each unit can be there once, the largest first. A sign, `+` or `-`,
    /// can stand in front.
    public static func parse(_ text: String) -> ICalDuration? {
        var bytes = Array(text.utf8)[...]
        var result = ICalDuration()
        if let sign = bytes.first, sign == UInt8(ascii: "-") || sign == UInt8(ascii: "+") {
            result.isNegative = sign == UInt8(ascii: "-")
            bytes.removeFirst()
        }
        guard bytes.popFirst() == UInt8(ascii: "P") else { return nil }
        // The units that can still come, in order. `T` moves on to the time.
        var units = Array("YMWDTHMS".utf8)[...]
        var inTime = false
        var parts = 0
        while let byte = bytes.first {
            if byte == UInt8(ascii: "T") {
                guard !inTime, bytes.count > 1 else { return nil }
                inTime = true
                units = Array("HMS".utf8)[...]
                bytes.removeFirst()
                continue
            }
            let digits = bytes.prefix(while: ASCII.isDigit)
            guard let value = ASCII.number(digits), digits.endIndex < bytes.endIndex else { return nil }
            let unit = bytes[digits.endIndex]
            guard unit != UInt8(ascii: "T"), let place = units.firstIndex(of: unit),
                  inTime || !units[..<place].contains(UInt8(ascii: "T")) else { return nil }
            units = units[(place + 1)...]
            bytes = bytes[(digits.endIndex + 1)...]
            switch (Unicode.Scalar(unit), inTime) {
            case ("Y", _): result.years = value
            case ("M", false): result.months = value
            case ("W", _): result.weeks = value
            case ("D", _): result.days = value
            case ("H", _): result.hours = value
            case ("M", true): result.minutes = value
            default: result.seconds = value
            }
            parts += 1
        }
        return parts > 0 ? result : nil
    }
}

/// A UTC offset: `[+-]HHMM[SS]` (RFC 5545 section 3.3.14).
public struct ICalUTCOffset: Sendable, Equatable, CustomStringConvertible {
    public let seconds: Int

    public init(seconds: Int) {
        self.seconds = seconds
    }

    public var description: String {
        let size = seconds.magnitude
        var s = seconds < 0 ? "-" : "+"
        for part in [size / 3600, size % 3600 / 60] + (size % 60 == 0 ? [] : [size % 60]) {
            s += ASCII.padded(Int(part), 2)
        }
        return s
    }

    /// Parses a UTC offset. Returns nil for invalid input.
    ///
    /// `-0000`, which RFC 5545 rules out, is read as no offset.
    public static func parse(_ text: String) -> ICalUTCOffset? {
        let bytes = Array(text.utf8)
        guard bytes.count == 5 || bytes.count == 7,
              bytes[0] == UInt8(ascii: "+") || bytes[0] == UInt8(ascii: "-"),
              let time = ICalTime.parse((bytes[1...] + (bytes.count == 5 ? [0x30, 0x30] : []))[...]),
              time.second < 60 else { return nil }
        return ICalUTCOffset(seconds: bytes[0] == UInt8(ascii: "-") ? -time.secondOfDay : time.secondOfDay)
    }
}

/// A period of time: a start with an end or a length, such as
/// `19970101T180000Z/PT5H30M` (RFC 5545 section 3.3.9).
public struct ICalPeriod: Sendable, Equatable, CustomStringConvertible {
    public enum Bound: Equatable, Sendable {
        case dateTime(ICalDateTime)
        case duration(ICalDuration)
    }

    /// The start, always a date-time in a period that was parsed.
    public let start: Bound
    public let end: Bound

    /// A period from one date-time to another.
    public init(start: ICalDateTime, end: ICalDateTime) {
        self.start = .dateTime(start)
        self.end = .dateTime(end)
    }

    /// A period that starts at a date-time and has a length.
    public init(start: ICalDateTime, duration: ICalDuration) {
        self.start = .dateTime(start)
        self.end = .duration(duration)
    }

    public var description: String {
        func render(_ b: Bound) -> String {
            switch b {
            case .dateTime(let dt): return dt.description
            case .duration(let d): return d.description
            }
        }
        return render(start) + "/" + render(end)
    }

    /// Parses a period. Returns nil for invalid input: the start has to be a
    /// date-time, and a length can't be negative.
    public static func parse(_ text: String) -> ICalPeriod? {
        let halves = text.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
        guard halves.count == 2, let start = ICalDateTime.parse(String(decoding: halves[0], as: UTF8.self)) else {
            return nil
        }
        let rest = String(decoding: halves[1], as: UTF8.self)
        if let end = ICalDateTime.parse(rest) { return ICalPeriod(start: start, end: end) }
        guard let length = ICalDuration.parse(rest), !length.isNegative else { return nil }
        return ICalPeriod(start: start, duration: length)
    }
}
