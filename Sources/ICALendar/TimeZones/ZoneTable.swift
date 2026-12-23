/// The offsets of a `VTIMEZONE` component (RFC 5545 section 3.6.5).
///
/// Every onset of its `STANDARD` and `DAYLIGHT` parts is listed: DTSTART, each
/// RDATE, and each occurrence of the RRULE. A yearly rule without an end is
/// listed for the years that calendars are about, and worked out on the spot
/// for others.
struct ZoneTable: Sendable {
    /// An instant, in seconds since 1970, and the offset from then on.
    private struct Onset {
        let utc: Int
        let offset: Int
    }

    /// One `STANDARD` or `DAYLIGHT` part.
    private struct Observance {
        let start: ICalDateTime
        let offsetFrom: Int
        let offsetTo: Int

        /// The onset at a local time, which is on the clock from before it.
        func onset(at local: ICalDateTime) -> Onset {
            Onset(utc: local.wallSeconds - (local.kind == .utc ? 0 : offsetFrom), offset: offsetTo)
        }

        /// The onsets that a rule gives, in order.
        func onsets(_ rule: Recur) -> some Sequence<Onset> {
            RecurrenceEngine(rule: rule, dtstart: start, zone: ResolvedZone(identifier: "", fixedOffset: offsetFrom))
                .occurrences.lazy.map { onset(at: $0.local) }
        }

        /// The same part with a DTSTART in a later year, for a yearly rule
        /// that has no end.
        func moved(toYear year: Int) -> Observance {
            var year = max(year, start.date.year)
            // A rule can take its day from a DTSTART of February 29.
            if start.date.month == 2, start.date.day == 29 { while !Gregorian.isLeap(year) { year -= 1 } }
            let date = ICalDate(year: year, month: start.date.month, day: start.date.day)
            return Observance(start: ICalDateTime(date: date, time: start.time, kind: .floating),
                              offsetFrom: offsetFrom, offsetTo: offsetTo)
        }
    }

    /// The years for which the table has the onsets of open rules too.
    private static let firstYear = 1900
    private static let lastYear = 2100
    /// More onsets than any real zone has. A rule can ask for one a second.
    private static let maxOnsets = 20_000

    private var onsets: [Onset] = []
    /// The yearly rules without an end.
    private var openRules: [(Observance, Recur)] = []
    /// The offset before the first onset.
    private var firstOffset = 0

    init(component: ICalComponent) {
        var first: (utc: Int, offsetFrom: Int)?
        for part in component.subcomponents where part.name == "STANDARD" || part.name == "DAYLIGHT" {
            guard let offsetTo = part.property("TZOFFSETTO").flatMap({ ICalUTCOffset.parse($0.value) })?.seconds,
                  let start = part.property("DTSTART")?.starts.first else { continue }
            let offsetFrom = part.property("TZOFFSETFROM").flatMap { ICalUTCOffset.parse($0.value) }?.seconds
            let observance = Observance(start: ICalDateTime(date: start.date, time: start.time, kind: .floating),
                                        offsetFrom: offsetFrom ?? offsetTo, offsetTo: offsetTo)
            let onset = observance.onset(at: observance.start)
            onsets.append(onset)
            if onset.utc < first?.utc ?? Int.max { first = (onset.utc, observance.offsetFrom) }
            onsets += part.properties("RDATE").flatMap(\.starts).map(observance.onset)
            for rule in part.properties("RRULE").compactMap(\.recur) { add(rule, of: observance) }
        }
        onsets.sort { $0.utc < $1.utc }
        firstOffset = first?.offsetFrom ?? 0
    }

    private mutating func add(_ rule: Recur, of observance: Observance) {
        let room = max(0, Self.maxOnsets - onsets.count)
        guard rule.freq == .yearly, rule.interval == 1, !rule.hasPart("COUNT"), !rule.hasPart("UNTIL") else {
            onsets += observance.onsets(rule).prefix(room)
            return
        }
        openRules.append((observance, rule))
        let end = Self.start(ofYear: Self.lastYear + 1)
        onsets += observance.moved(toYear: Self.firstYear - 2).onsets(rule).prefix(room).prefix { $0.utc < end }
    }

    /// The offset in effect at an instant, in seconds since 1970.
    func offset(at utc: Int) -> Int {
        var low = 0, high = onsets.count
        while low < high {
            let middle = (low + high) / 2
            if onsets[middle].utc <= utc { low = middle + 1 } else { high = middle }
        }
        var latest = low > 0 ? onsets[low - 1] : nil
        if !openRules.isEmpty, utc < Self.start(ofYear: Self.firstYear) || utc >= Self.start(ofYear: Self.lastYear + 1) {
            let year = ICalDateTime(wallSeconds: utc, kind: .utc).date.year
            for (observance, rule) in openRules where year > observance.start.date.year {
                for onset in observance.moved(toYear: year - 2).onsets(rule).prefix(while: { $0.utc <= utc })
                where onset.utc > latest?.utc ?? Int.min { latest = onset }
            }
        }
        return latest?.offset ?? firstOffset
    }

    private static func start(ofYear year: Int) -> Int {
        Gregorian.epochDays(year: year, month: 1, day: 1) * 86_400
    }
}
