import XCTest
@testable import ICALendar

/// Seeded property tests: random valid documents and values must round-trip
/// (`parse(serialize(x)) == x`, and serializing again is stable), and random
/// valid rules must expand in line with RFC 5545 invariants.
final class PropertyRoundTripTests: XCTestCase {

    // MARK: Generators

    private static let nameChars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
    private static let textPool: [String] = [
        "a", "Z", "0", " ", ":", ";", ",", "\\", "\"", "=", "\t", "é", "ß", "日本", "🎉", "e\u{301}",
        "\u{FEFF}", "٣", "½", "ﬁ", "x-", "END:", "BEGIN:", "mailto:alice@example.com",
    ]

    private func name(_ g: inout SplitMix64, prefix: String = "") -> String {
        var s = prefix
        for _ in 0..<g.int(1...8) { s.append(g.pick(Self.nameChars)) }
        // A property literally named BEGIN or END would read as a component.
        return s == "BEGIN" || s == "END" ? s + "X" : s
    }

    private func text(_ g: inout SplitMix64, maxPieces: Int) -> String {
        var s = ""
        for _ in 0..<g.int(0...maxPieces) { s += g.pick(Self.textPool) }
        return s
    }

    private func property(_ g: inout SplitMix64) -> ICalProperty {
        let pname = g.chance(30) ? name(&g, prefix: "X-") : g.pick(["SUMMARY", "DESCRIPTION", "UID", "LOCATION"])
        var params: [ICalProperty.Parameter] = []
        for _ in 0..<g.int(0...2) {
            var pn = name(&g)
            if g.chance(30) { pn = pn.lowercased() } // parameter names keep their case
            // Parameter values cannot contain DQUOTE (RFC 5545 3.2).
            let values = (0..<g.int(0...2)).map { _ in
                text(&g, maxPieces: 3).replacingOccurrences(of: "\"", with: "'")
            }
            params.append(ICalProperty.Parameter(name: pn, values: values))
        }
        let value = g.chance(10) ? String(repeating: "é日a", count: g.int(20...60)) : text(&g, maxPieces: 8)
        return ICalProperty(name: pname, parameters: params, value: value)
    }

    private func component(_ g: inout SplitMix64, depth: Int) -> ICalComponent {
        var items: [ICalComponent.Item] = []
        for _ in 0..<g.int(0...4) {
            if depth < 4 && g.chance(25) {
                items.append(.component(component(&g, depth: depth + 1)))
            } else {
                items.append(.property(property(&g)))
            }
        }
        return ICalComponent(name: depth == 0 ? "VCALENDAR" : name(&g, prefix: "V"), items: items)
    }

    // MARK: Documents

    func testRandomDocumentsRoundTrip() throws {
        var g = SplitMix64(seed: 0x1CA1_E4DA)
        for i in 0..<300 {
            let cal = ICalCalendar(root: component(&g, depth: 0))
            let text = cal.serialized
            let parsed = try ICalCalendar.parse(text)
            XCTAssertEqual(parsed, cal, "case \(i)")
            XCTAssertEqual(parsed.serialized, text, "case \(i)")
            for line in text.components(separatedBy: "\r\n") {
                XCTAssertLessThanOrEqual(line.utf8.count, 75, "case \(i)")
            }
            // Dropping the final END line (and anything after it) must throw
            // in strict mode.
            if let cut = text.range(of: "END:VCALENDAR", options: .backwards) {
                XCTAssertThrowsError(try ICalCalendar.parse(String(text[..<cut.lowerBound]), strict: true), "case \(i)")
            }
        }
    }

    func testTextEscapingNeverLeavesALineBreak() {
        var g = SplitMix64(seed: 0x7E47)
        let pool = Self.textPool + ["\n", "\r", "\r\n", "\\n", "\\,"]
        for _ in 0..<500 {
            var raw = ""
            for _ in 0..<g.int(0...8) { raw += g.pick(pool) }
            let escaped = TextEscape.escape(raw)
            XCTAssertFalse(escaped.unicodeScalars.contains { $0 == "\r" || $0 == "\n" }, raw.debugDescription)
            let expected = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            XCTAssertEqual(TextEscape.unescape(escaped), expected, raw.debugDescription)
        }
    }

    // MARK: Values

    func testRandomValuesRoundTrip() {
        var g = SplitMix64(seed: 0xDA7E)
        for _ in 0..<2000 {
            let y = g.int(0...9999), m = g.int(1...12)
            let date = ICalDate(year: y, month: m, day: g.int(1...Gregorian.daysInMonth(year: y, month: m)))
            XCTAssertEqual(ICalDate.parse(date.description), date)
            let time = ICalTime(hour: g.int(0...23), minute: g.int(0...59), second: g.int(0...59))
            XCTAssertEqual(ICalTime.parse(time.description), time)
            let dt = ICalDateTime(date: date, time: time, kind: g.chance(50) ? .utc : .floating)
            XCTAssertEqual(ICalDateTime.parse(dt.description), dt)
            let off = ICalUTCOffset(seconds: (g.chance(50) ? 1 : -1) * (g.int(0...23) * 3600 + g.int(0...59) * 60 + g.int(0...59)))
            XCTAssertEqual(ICalUTCOffset.parse(off.description), off)
            var d = ICalDuration(isNegative: g.chance(50), weeks: g.int(0...3) * g.below(2),
                                 days: g.int(0...400) * g.below(2), hours: g.int(0...30) * g.below(2),
                                 minutes: g.int(0...90) * g.below(2), seconds: g.int(0...90) * g.below(2))
            if d.weeks == 0 && d.days == 0 && d.hours == 0 && d.minutes == 0 && d.seconds == 0 { d.days = 1 }
            // Weeks can't stand next to another unit and are written as days.
            let read = ICalDuration.parse(d.description)
            XCTAssertEqual(read?.isStandard, true, d.description)
            if let read, read.weeks != d.weeks { d.days += (d.weeks - read.weeks) * 7; d.weeks = read.weeks }
            XCTAssertEqual(read, d)
        }
    }

    // MARK: Recurrence

    private func rule(_ g: inout SplitMix64) -> String {
        let freq = g.pick(Recur.Freq.allCases)
        var parts = ["FREQ=\(freq.rawValue)"]
        if g.chance(70) { parts.append("COUNT=\(g.int(1...12))") } else {
            parts.append("UNTIL=\(g.int(2025...2040))0101T000000")
        }
        // Keep the rules satisfiable enough to stay fast: an INTERVAL at the
        // FREQ's own BY* level, or BYSETPOS on a one-instant period, can make
        // a rule that only ends at the engine's iteration caps.
        let subDaily = freq == .hourly || freq == .minutely || freq == .secondly
        if g.chance(40) && !subDaily { parts.append("INTERVAL=\(g.int(1...5))") }
        func list(_ name: String, _ values: [String], _ n: ClosedRange<Int>) {
            let picked = (0..<g.int(n)).map { _ in g.pick(values) }
            parts.append(name + "=" + Set(picked).sorted().joined(separator: ","))
        }
        let weekdays = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
        if g.chance(30) { list("BYMONTH", (1...12).map(String.init), 1...3) }
        if g.chance(25) { list("BYMONTHDAY", (1...31).map(String.init) + (1...31).map { "-\($0)" }, 1...3) }
        if g.chance(30) {
            let ordinals = freq == .monthly || freq == .yearly
            list("BYDAY", weekdays.map { d in ordinals && g.chance(40) ? "\(g.pick(["", "+", "-"]))\(g.int(1...5))\(d)" : d }, 1...3)
        }
        if freq == .yearly && g.chance(20) { list("BYYEARDAY", ["1", "60", "100", "366", "-1", "-366"], 1...2) }
        if freq == .yearly && g.chance(20) { list("BYWEEKNO", ["1", "20", "52", "53", "-1"], 1...2) }
        if g.chance(25) { list("BYHOUR", (0...23).map(String.init), 1...3) }
        if g.chance(20) { list("BYMINUTE", (0...59).map(String.init), 1...2) }
        if g.chance(15) { list("BYSECOND", (0...59).map(String.init), 1...2) }
        if g.chance(15) && !subDaily && freq != .daily { list("BYSETPOS", ["1", "2", "-1", "-2"], 1...2) }
        if g.chance(15) { parts.append("WKST=" + g.pick(weekdays)) }
        return parts.joined(separator: ";")
    }

    func testRandomRulesSatisfyRFCInvariants() throws {
        var g = SplitMix64(seed: 0x5EED_0001)
        for i in 0..<400 {
            let text = rule(&g)
            let r = try XCTUnwrap(Recur.parse(text))
            XCTAssertEqual(Recur.parse(r.description), r)
            // Random BYMONTH/BYMONTHDAY pairs can be unsatisfiable; such a
            // rule must expand to nothing.
            var unsatisfiable = false
            do { try r.validate() } catch RecurError.unsatisfiable { unsatisfiable = true } catch where r.isExpandable {
                // A combination that RFC 5545 rules out, but that has an evident
                // meaning: it still has to satisfy the rest of the test.
            } catch {
                XCTFail("\(text): \(error)")
            }
            let start = ICalDateTime(date: ICalDate(year: g.int(1990...2030), month: g.int(1...12), day: g.int(1...28)),
                                     time: ICalTime(hour: g.int(0...23), minute: g.int(0...59), second: 0),
                                     kind: .floating)
            var it = RecurrenceEngine(rule: r, dtstart: start).occurrences.makeIterator()
            var got: [ICalDateTime] = []
            while got.count < 25, let o = it.next() { got.append(o.local) }
            let ctx = "case \(i): \(text) from \(start)"
            if unsatisfiable { XCTAssertEqual(got, [], ctx) }
            XCTAssertEqual(got, got.sorted(), ctx)
            XCTAssertEqual(Set(got).count, got.count, ctx)
            XCTAssertTrue(got.allSatisfy { $0 >= start }, ctx)
            if let count = r.count { XCTAssertLessThanOrEqual(got.count, count, ctx) }
            if let until = r.until { XCTAssertTrue(got.allSatisfy { $0 <= until }, ctx) }
            for o in got {
                if !r.byMonth.isEmpty { XCTAssertTrue(r.byMonth.contains(o.date.month), ctx) }
                if !r.byHour.isEmpty { XCTAssertTrue(r.byHour.contains(o.time.hour), ctx) }
                if !r.byMinute.isEmpty { XCTAssertTrue(r.byMinute.contains(o.time.minute), ctx) }
                if !r.bySecond.isEmpty { XCTAssertTrue(r.bySecond.contains(o.time.second), ctx) }
                if !r.byDay.isEmpty {
                    let wd = Gregorian.dayOfWeek(year: o.date.year, month: o.date.month, day: o.date.day)
                    XCTAssertTrue(r.byDay.contains { $0.weekday == wd }, ctx)
                }
                if !r.byMonthDay.isEmpty {
                    let dim = Gregorian.daysInMonth(year: o.date.year, month: o.date.month)
                    XCTAssertTrue(r.byMonthDay.contains { $0 == o.date.day || dim + $0 + 1 == o.date.day }, ctx)
                }
            }
        }
    }
}
