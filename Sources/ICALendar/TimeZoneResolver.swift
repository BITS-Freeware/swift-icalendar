import Foundation

/// A resolved time zone: knows the UTC offset at any instant and can turn a
/// local wall-clock date-time into a UTC instant, handling DST gaps and
/// overlaps per RFC 5545.
public struct ResolvedZone {
    /// The UTC offset (seconds) in effect at the given UTC instant.
    public let offsetAt: (Date) -> Int
    /// The identifier this zone was resolved from.
    public let identifier: String

    init(identifier: String, offsetAt: @escaping (Date) -> Int) {
        self.identifier = identifier
        self.offsetAt = offsetAt
    }

    public func offset(atUTC date: Date) -> Int { offsetAt(date) }

    /// Converts a UTC instant to the zone's local wall-clock date-time.
    public func local(fromUTC utc: Date) -> ICalDateTime {
        let o = offsetAt(utc)
        return wallClock(fromEpoch: utc.timeIntervalSince1970 + Double(o))
    }

    /// Whether a local wall-clock date-time actually exists in this zone.
    ///
    /// Returns false for times inside a DST gap (spring forward), where the
    /// wall clock jumps ahead and the time never occurs. Per RFC 5545 such
    /// occurrences are skipped.
    public func existsLocal(_ local: ICalDateTime) -> Bool {
        let approx = wallClockEpoch(local)
        // A local time exists iff some UTC instant maps to it. The wall-clock
        // instant interpreted as UTC (approx) may straddle a transition, so
        // try the offset at approx and the offset at the resulting candidate
        // UTC instant; either round-tripping proves the time exists.
        let o1 = offsetAt(Date(timeIntervalSince1970: approx))
        let utc1 = approx - Double(o1)
        if offsetAt(Date(timeIntervalSince1970: utc1)) == o1 { return true }
        let o2 = offsetAt(Date(timeIntervalSince1970: utc1))
        let utc2 = approx - Double(o2)
        if offsetAt(Date(timeIntervalSince1970: utc2)) == o2 { return true }
        return false
    }

    /// Converts a local wall-clock date-time to a UTC instant.
    ///
    /// - Gap (spring forward): the local time does not exist; it is shifted
    ///   forward by the gap length.
    /// - Overlap (fall back): the local time occurs twice; the earlier
    ///   (first) occurrence is chosen.
    public func utc(fromLocal local: ICalDateTime) -> Date {
        let approx = wallClockEpoch(local)
        let o1 = offsetAt(Date(timeIntervalSince1970: approx))
        var utc = approx - Double(o1)
        let o2 = offsetAt(Date(timeIntervalSince1970: utc))
        if o2 != o1 {
            let displayed = utc + Double(o2)
            if displayed > approx {
                utc = approx - Double(o2) // gap: shift forward
            }
            // overlap: keep the earlier occurrence (current `utc`)
        }
        return Date(timeIntervalSince1970: utc)
    }
}

/// Resolves a TZID to a `ResolvedZone`.
public enum TimeZoneResolver {
    /// Resolves `tzid` using the calendar's own `VTIMEZONE` components first,
    /// then Foundation's `TimeZone`.
    public static func resolve(_ tzid: String, in calendar: Calendar) -> ResolvedZone? {
        if let vtz = calendar.root.subcomponents.first(where: {
            $0.name == "VTIMEZONE" && $0.property("TZID")?.value == tzid
        }) {
            let table = VTimezoneTable(component: vtz)
            return ResolvedZone(identifier: tzid) { table.offset(atUTC: $0) }
        }
        if let tz = TimeZone(identifier: tzid) {
            return ResolvedZone(identifier: tzid) { tz.secondsFromGMT(for: $0) }
        }
        return nil
    }
}

/// Epoch seconds of a wall-clock date-time, treating it as if it were UTC.
private func wallClockEpoch(_ dt: ICalDateTime) -> TimeInterval {
    var comps = DateComponents()
    comps.year = dt.date.year
    comps.month = dt.date.month
    comps.day = dt.date.day
    comps.hour = dt.time.hour
    comps.minute = dt.time.minute
    comps.second = dt.time.second
    var cal = Foundation.Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    return (cal.date(from: comps)?.timeIntervalSince1970) ?? 0
}

/// The wall-clock date-time for a given epoch second count (UTC-based).
private func wallClock(fromEpoch epoch: TimeInterval) -> ICalDateTime {
    var c = Foundation.Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    let comps = c.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                 from: Date(timeIntervalSince1970: epoch))
    return ICalDateTime(
        date: ICalDate(year: comps.year ?? 1970, month: comps.month ?? 1, day: comps.day ?? 1),
        time: ICalTime(hour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0),
        kind: .floating)
}

/// An `ICalDateTime` (kind `.utc`) for a Foundation `Date` (a UTC instant).
func icalDateTimeUTC(_ date: Date) -> ICalDateTime {
    var c = Foundation.Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    let comps = c.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return ICalDateTime(
        date: ICalDate(year: comps.year ?? 1970, month: comps.month ?? 1, day: comps.day ?? 1),
        time: ICalTime(hour: comps.hour ?? 0, minute: comps.minute ?? 0, second: comps.second ?? 0),
        kind: .utc)
}

/// A Foundation `Date` (UTC instant) for an `ICalDateTime` with kind `.utc`.
/// The wall-clock components are interpreted as UTC.
func foundationDate(_ dt: ICalDateTime) -> Date {
    Date(timeIntervalSince1970: wallClockEpoch(dt))
}

/// Builds a sorted transition table from a `VTIMEZONE` component.
struct VTimezoneTable {
    private struct Rule {
        let dtstart: ICalDateTime
        let rrule: Recur?
        let offsetFrom: Int
        let offsetTo: Int
    }

    /// Sorted (UTC instant, offset in effect from that instant).
    private let transitions: [(Date, Int)]
    private let firstOffset: Int

    init(component: Component) {
        var rules: [Rule] = []
        for r in component.subcomponents where r.name == "STANDARD" || r.name == "DAYLIGHT" {
            guard
                let dtText = r.property("DTSTART")?.value,
                let dt = ICalDateTime.parse(dtText),
                let offToText = r.property("TZOFFSETTO")?.value,
                let offTo = ICalUTCOffset.parse(offToText)?.seconds
            else { continue }
            let offFromText = r.property("TZOFFSETFROM")?.value
            let offFrom = offFromText.flatMap { ICalUTCOffset.parse($0)?.seconds } ?? offTo
            let rruleText = r.property("RRULE")?.value
            rules.append(Rule(dtstart: dt,
                              rrule: rruleText.flatMap { Recur.parse($0) },
                              offsetFrom: offFrom, offsetTo: offTo))
        }
        guard !rules.isEmpty else {
            let offText = component.subcomponents.first(where: { $0.name == "STANDARD" })?
                .property("TZOFFSETTO")?.value
            let off = offText.flatMap { ICalUTCOffset.parse($0)?.seconds } ?? 0
            transitions = []
            firstOffset = off
            return
        }

        var table: [(Date, Int)] = []
        let minYear = rules.map { $0.dtstart.date.year }.min() ?? 1970
        for year in minYear...2100 {
            for rule in rules {
                guard let local = Self.localTransition(rule: rule, inYear: year) else { continue }
                // The transition's UTC instant is the local wall time
                // interpreted in the offset that was in effect before the
                // transition (TZOFFSETFROM).
                let utc = wallClockEpoch(local) - Double(rule.offsetFrom)
                table.append((Date(timeIntervalSince1970: utc), rule.offsetTo))
            }
        }
        table.sort { $0.0 < $1.0 }
        transitions = table
        firstOffset = rules.first!.offsetFrom
    }

    /// The local wall-clock transition time for `rule` in `year`, or nil if
    /// the rule does not fire that year.
    private static func localTransition(rule: Rule, inYear year: Int) -> ICalDateTime? {
        let base = rule.dtstart
        guard let rrule = rule.rrule, rrule.freq == .yearly else {
            guard base.date.year == year else { return nil }
            return base
        }
        let byMonth = rrule.part("BYMONTH")?.values.compactMap { Int($0) } ?? [base.date.month]
        let byDay = rrule.part("BYDAY")?.values
        if let byDay = byDay, !byDay.isEmpty {
            return Self.nthWeekday(year: year, month: byMonth.first ?? base.date.month,
                                    byDay: byDay, time: base.time)
        }
        let month = byMonth.first ?? base.date.month
        let day = min(base.date.day, Self.daysInMonth(year: year, month: month))
        return ICalDateTime(date: ICalDate(year: year, month: month, day: day),
                             time: base.time, kind: .floating)
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default:
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return leap ? 29 : 28
        }
    }

    /// Finds the local time of the `n`th weekday in a month. A positive `n`
    /// counts from the first day; a negative `n` counts from the last
    /// (e.g. -1 = last occurrence, per RFC 5545 BYDAY).
    private static func nthWeekday(year: Int, month: Int, byDay: [String], time: ICalTime) -> ICalDateTime? {
        guard let token = byDay.first, let (n, weekday) = Self.parseByDay(token) else { return nil }
        let maxDay = Self.daysInMonth(year: year, month: month)
        let firstDow = Self.dow(year: year, month: month, day: 1)
        var day: Int?
        if let n = n, n > 0 {
            let delta = (weekday - firstDow + 7) % 7
            let candidate = 1 + delta + (n - 1) * 7
            if candidate <= maxDay { day = candidate }
        } else {
            // Count occurrences of `weekday` from the last day backwards.
            // n == nil means "last" (count 1); n < 0 means |n|th from the end.
            let count = n.map { abs($0) } ?? 1
            var seen = 0
            var d = maxDay
            while d >= 1 {
                if Self.dow(year: year, month: month, day: d) == weekday {
                    seen += 1
                    if seen == count { day = d; break }
                }
                d -= 1
            }
        }
        guard let d = day else { return nil }
        return ICalDateTime(date: ICalDate(year: year, month: month, day: d),
                             time: time, kind: .floating)
    }

    private static func parseByDay(_ token: String) -> (n: Int?, weekday: Int)? {
        var s = token
        var negative = false
        if s.hasPrefix("-") { negative = true; s = String(s.dropFirst()) }
        var digits = ""
        while s.first?.isNumber == true {
            digits.append(s.first!)
            s = String(s.dropFirst())
        }
        var n: Int?
        if !digits.isEmpty { n = (negative ? -1 : 1) * Int(digits)! }
        guard s.count == 2, let wd = Self.weekdayIndex(s) else { return nil }
        return (n, wd)
    }

    private static func weekdayIndex(_ s: String) -> Int? {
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

    /// Day of week (0=Sunday) for a Gregorian date.
    private static func dow(year: Int, month: Int, day: Int) -> Int {
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day
        let cal = Foundation.Calendar(identifier: .gregorian)
        guard let d = cal.date(from: comps) else { return 0 }
        return (cal.component(.weekday, from: d) - 1 + 7) % 7
    }

    /// The offset in effect at a UTC instant.
    func offset(atUTC date: Date) -> Int {
        guard !transitions.isEmpty else { return firstOffset }
        var lo = 0, hi = transitions.count - 1, ans = -1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if transitions[mid].0 <= date {
                ans = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        if ans == -1 { return firstOffset }
        return transitions[ans].1
    }
}

// MARK: - Recur helpers

extension Recur {
    /// The part with the given name, if present.
    func part(_ name: String) -> Part? {
        parts.first { $0.name == name }
    }
}
