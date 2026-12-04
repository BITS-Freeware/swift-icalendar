/// A duration: `[-]P[nY][nM][nW][nD][T[nH][nM][nS]]` (RFC 5545 3.3.6).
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

    public var description: String {
        var s = isNegative ? "-" : ""
        s += "P"
        if years != 0 { s += "\(years)Y" }
        if months != 0 { s += "\(months)M" }
        if weeks != 0 { s += "\(weeks)W" }
        if days != 0 { s += "\(days)D" }
        if hours != 0 || minutes != 0 || seconds != 0 {
            s += "T"
            if hours != 0 { s += "\(hours)H" }
            if minutes != 0 { s += "\(minutes)M" }
            if seconds != 0 { s += "\(seconds)S" }
        }
        return s
    }

    /// Parses a duration. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalDuration? {
        var s = text
        var negative = false
        if s.hasPrefix("-") {
            negative = true
            s = String(s.dropFirst())
        }
        guard s.hasPrefix("P") else { return nil }
        s = String(s.dropFirst())

        var d = ICalDuration(isNegative: negative)
        var inTime = false
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "T" {
                inTime = true
                i = s.index(after: i)
                continue
            }
            guard c.isASCII, c.isNumber else { return nil }
            var num = ""
            while i < s.endIndex, s[i].isASCII, s[i].isNumber {
                num.append(s[i])
                i = s.index(after: i)
            }
            guard let value = Int(num), i < s.endIndex else { return nil }
            let unit = s[i]
            i = s.index(after: i)
            switch (unit, inTime) {
            case ("Y", false): d.years = value
            case ("M", false): d.months = value
            case ("W", false): d.weeks = value
            case ("D", false): d.days = value
            case ("H", true): d.hours = value
            case ("M", true): d.minutes = value
            case ("S", true): d.seconds = value
            default: return nil
            }
        }
        // At least one component is required.
        let hasDate = d.years != 0 || d.months != 0 || d.weeks != 0 || d.days != 0
        let hasTime = d.hours != 0 || d.minutes != 0 || d.seconds != 0
        guard hasDate || hasTime else { return nil }
        return d
    }
}

/// A UTC offset: `[+-]HHMM[SS]` (RFC 5545 3.3.8).
public struct ICalUTCOffset: Sendable, Equatable, CustomStringConvertible {
    public let seconds: Int

    public init(seconds: Int) {
        self.seconds = seconds
    }

    public var description: String {
        let sign = seconds < 0 ? "-" : "+"
        let abs = Swift.abs(seconds)
        let h = abs / 3600
        let m = (abs % 3600) / 60
        let s = abs % 60
        if s == 0 {
            return String(format: "%@%02d%02d", sign, h, m)
        }
        return String(format: "%@%02d%02d%02d", sign, h, m, s)
    }

    /// Parses a UTC offset. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalUTCOffset? {
        var s = text
        var sign = 1
        if s.hasPrefix("+") { s = String(s.dropFirst()) }
        else if s.hasPrefix("-") { sign = -1; s = String(s.dropFirst()) }
        else { return nil }
        let c = Array(s)
        guard c.count == 4 || c.count == 6, c.allSatisfy({ $0.isASCII && $0.isNumber }),
              let h = Int(String(c[0...1])),
              let m = Int(String(c[2...3])),
              let sec = c.count == 6 ? Int(String(c[4...5])) : 0 else { return nil }
        guard h <= 23, m <= 59, sec <= 59 else { return nil }
        return ICalUTCOffset(seconds: sign * (h * 3600 + m * 60 + sec))
    }
}

/// A period: `START/END` where each side is a DATE-TIME or a DURATION
/// (RFC 5545 3.3.7).
public struct ICalPeriod: Sendable, Equatable, CustomStringConvertible {
    public enum Bound: Equatable, Sendable {
        case dateTime(ICalDateTime)
        case duration(ICalDuration)
    }

    public let start: Bound
    public let end: Bound

    public var description: String {
        func render(_ b: Bound) -> String {
            switch b {
            case .dateTime(let dt): return dt.description
            case .duration(let d): return d.description
            }
        }
        return render(start) + "/" + render(end)
    }

    /// Parses a period. Returns nil for invalid input.
    public static func parse(_ text: String) -> ICalPeriod? {
        guard let slash = text.firstIndex(of: "/") else { return nil }
        let left = String(text[..<slash])
        let right = String(text[text.index(after: slash)...])
        func bound(_ s: String) -> Bound? {
            if let dt = ICalDateTime.parse(s) { return .dateTime(dt) }
            if let d = ICalDuration.parse(s) { return .duration(d) }
            return nil
        }
        guard let a = bound(left), let b = bound(right) else { return nil }
        return ICalPeriod(start: a, end: b)
    }
}
