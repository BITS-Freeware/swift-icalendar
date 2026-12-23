/// A recurrence rule value (RFC 5545 section 3.3.10): `FREQ=...;PART=...`.
///
/// This type parses and serializes the RRULE value. Recurrence expansion
/// (producing the actual dates) is the job of `RecurrenceSet`.
public struct Recur: Sendable, Equatable, CustomStringConvertible {
    public enum Freq: String, Equatable, CaseIterable, Sendable {
        case secondly = "SECONDLY"
        case minutely = "MINUTELY"
        case hourly = "HOURLY"
        case daily = "DAILY"
        case weekly = "WEEKLY"
        case monthly = "MONTHLY"
        case yearly = "YEARLY"
    }

    /// A single rule part and its (possibly multi-valued) value.
    public struct Part: Equatable, CustomStringConvertible, Sendable {
        public let name: String
        public let values: [String]
        public var description: String {
            name + "=" + values.joined(separator: ",")
        }
        public init(name: String, values: [String]) {
            self.name = name
            self.values = values
        }
    }

    public let freq: Freq
    /// All parts in order, including FREQ.
    public var parts: [Part]

    public init(freq: Freq, parts: [Part]) {
        self.freq = freq
        self.parts = parts
    }

    /// Makes a rule from typed parts. Those that are left out are not in the
    /// rule.
    ///
    /// Nothing is checked here: see `validate()`. A rule can have a `count` or
    /// an `until`, not both, and `until` has to be in UTC unless DTSTART is a
    /// floating time. For an all-day event, `untilDate` is the last day.
    public init(freq: Freq, interval: Int = 1, count: Int? = nil, until: ICalDateTime? = nil,
                untilDate: ICalDate? = nil, byMonth: [Int] = [], byWeekNo: [Int] = [], byYearDay: [Int] = [],
                byMonthDay: [Int] = [], byDay: [ByDay] = [], byHour: [Int] = [], byMinute: [Int] = [],
                bySecond: [Int] = [], bySetPos: [Int] = [], wkst: Int? = nil) {
        var parts = [Part(name: "FREQ", values: [freq.rawValue])]
        func add(_ name: String, _ values: [String]) {
            if !values.isEmpty { parts.append(Part(name: name, values: values)) }
        }
        if interval != 1 { add("INTERVAL", [String(interval)]) }
        add("COUNT", count.map { [String($0)] } ?? [])
        add("UNTIL", (until?.description ?? untilDate?.description).map { [$0] } ?? [])
        for (name, numbers) in [("BYMONTH", byMonth), ("BYWEEKNO", byWeekNo), ("BYYEARDAY", byYearDay),
                                ("BYMONTHDAY", byMonthDay)] {
            add(name, numbers.map(String.init))
        }
        add("BYDAY", byDay.map(\.description))
        for (name, numbers) in [("BYHOUR", byHour), ("BYMINUTE", byMinute), ("BYSECOND", bySecond),
                                ("BYSETPOS", bySetPos)] {
            add(name, numbers.map(String.init))
        }
        add("WKST", wkst.map { [ByDay(ordinal: nil, weekday: $0).description] } ?? [])
        self.init(freq: freq, parts: parts)
    }

    /// The rule as it is written. `freq` is always there, also if `parts`
    /// doesn't have it.
    public var description: String {
        let written = hasPart("FREQ") ? parts : [Part(name: "FREQ", values: [freq.rawValue])] + parts
        return written.map(\.description).joined(separator: ";")
    }

    /// Parses an RRULE value. Returns nil for a value that isn't a list of
    /// `NAME=VALUE` parts with a FREQ. Names are turned into upper case.
    ///
    /// This checks the syntax only: see `validate()`.
    public static func parse(_ text: String) -> Recur? {
        var parts: [Part] = []
        var freq: Freq?
        for chunk in text.utf8.split(separator: UInt8(ascii: ";")) {
            guard let equals = chunk.firstIndex(of: UInt8(ascii: "=")) else { return nil }
            let name = ASCII.uppercased(String(decoding: chunk[..<equals], as: UTF8.self))
            let values = chunk[chunk.index(after: equals)...].split(separator: UInt8(ascii: ","))
                .map { String(decoding: $0, as: UTF8.self) }
            if name == "FREQ", freq == nil {
                guard let value = values.first, let known = Freq(rawValue: ASCII.uppercased(value)) else { return nil }
                freq = known
            }
            parts.append(Part(name: name, values: values))
        }
        return freq.map { Recur(freq: $0, parts: parts) }
    }
}
