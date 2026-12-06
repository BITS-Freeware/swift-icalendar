import XCTest
import Foundation
@testable import ICALendar

/// A seeded mutation fuzzer over the interop corpus and hand-written hostile
/// shapes. Any trap fails the run (it kills the test process). Each parsed
/// result must round-trip, and every rule found must expand without
/// trapping. The default case count keeps the suite fast; set
/// `ICAL_FUZZ_CASES` (and optionally `ICAL_FUZZ_SEED`) for a longer run.
final class FuzzTests: XCTestCase {

    private static let hostile: [String] = [
        "BEGIN:VCALENDAR\r\nBEGIN:VTIMEZONE\r\nTZID:X\r\nBEGIN:STANDARD\r\nDTSTART:19700101T000000\r\n"
            + "TZOFFSETFROM:+0100\r\nTZOFFSETTO:+0000\r\nRRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU\r\n"
            + "END:STANDARD\r\nEND:VTIMEZONE\r\nBEGIN:VEVENT\r\nDTSTART;TZID=X:20240101T090000\r\n"
            + "RRULE:FREQ=DAILY;COUNT=5;BYHOUR=9,17\r\nEXDATE;TZID=X:20240102T090000\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n",
        "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20240101T090000Z\r\n"
            + "RRULE:FREQ=MONTHLY;INTERVAL=2;BYDAY=1MO,-1FR;BYSETPOS=1,-1;UNTIL=20300101T000000Z\r\n"
            + "END:VEVENT\r\nEND:VCALENDAR\r\n",
    ]

    private static let inserts: [String] = [
        "9223372036854775807", "-9223372036854775808", "99999999999999999999", "0", "-1", "366", "-366",
        "٣", "½", "①", "\u{301}", "\u{FEFF}", "\u{FFFD}", "日本", "\r\n", "\r\n ", "\n", "\"", ";", ":", ",",
        "BEGIN:X\r\n", "END:X\r\n", "END:VCALENDAR\r\n", "BEGIN:VCALENDAR\r\n",
        "RRULE:FREQ=SECONDLY;INTERVAL=0\r\n", "RRULE:FREQ=YEARLY;BYYEARDAY=-366;BYWEEKNO=-53\r\n",
        "DTSTART:00000101T000000\r\n", "DTSTART:99991231T235959\r\n", "TZOFFSETTO:+2359\r\n",
    ]

    private static func corpus() -> [String] {
        let dir = URL(fileURLWithPath: #file).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Interop")
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasSuffix(".ics") }.sorted()
        let files = names.compactMap { try? Data(contentsOf: dir.appendingPathComponent($0)) }
            .map { String(decoding: $0, as: UTF8.self) }
        return files + hostile + [VerificationParsingTests.realWorld.joined(separator: "\r\n") + "\r\n"]
    }

    private func mutate(_ text: String, _ g: inout SplitMix64) -> String {
        var bytes = Array(text.utf8)
        for _ in 0..<g.int(1...3) {
            guard !bytes.isEmpty else { break }
            let at = g.below(bytes.count)
            switch g.below(7) {
            case 0: bytes[at] ^= UInt8(1 << g.below(8))                 // bit flip
            case 1: bytes = Array(bytes[..<at])                          // truncate
            case 2:                                                      // duplicate a slice
                let end = min(bytes.count, at + g.int(1...200))
                bytes.insert(contentsOf: bytes[at..<end], at: end)
            case 3: bytes.insert(contentsOf: Array(g.pick(Self.inserts).utf8), at: at)
            case 4: bytes.insert(contentsOf: [0xED, 0xA0, 0x80], at: at) // lone surrogate bytes
            case 5:                                                      // deep nesting
                let n = g.pick([10, 300, 5000])
                bytes.insert(contentsOf: Array(String(repeating: "BEGIN:X\r\n", count: n).utf8), at: at)
            default:                                                     // case swap
                if bytes[at] >= 65 && bytes[at] <= 122 { bytes[at] ^= 0x20 }
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Exercises everything reachable from a parsed calendar.
    private func exercise(_ cal: ICALendar.Calendar) {
        XCTAssertEqual(try? ICALendar.Calendar.parse(cal.serialized), cal)
        _ = CalendarValidator.validate(cal)
        var stack = [cal.root]
        while let c = stack.popLast() {
            stack += c.subcomponents
            if c.name == "VTIMEZONE", let id = c.property("TZID")?.value,
               let z = TimeZoneResolver.resolve(id, in: cal) {
                let wall = ICalDateTime.parse("20240310T023000")!
                _ = z.local(fromUTC: foundationDate(ICalDateTime.parse("20241103T063000Z")!))
                _ = z.existsLocal(wall); _ = z.utc(fromLocal: wall)
            }
            for p in c.properties {
                _ = ICalDateTime.parse(p.value); _ = ICalDate.parse(p.value); _ = ICalTime.parse(p.value)
                _ = ICalDuration.parse(p.value); _ = ICalUTCOffset.parse(p.value)
                _ = TextEscape.unescape(p.value)
            }
            guard let rr = c.property("RRULE").flatMap({ Recur.parse($0.value) }) else { continue }
            _ = try? rr.validate()
            let dtProp = c.property("DTSTART")
            let start = dtProp.flatMap { ICalDateTime.parse($0.value) }
                ?? ICalDateTime.parse("20240101T090000")!
            let tzid = dtProp?.parameters.first { $0.name == "TZID" }?.values.first
            let zone = tzid.flatMap { TimeZoneResolver.resolve($0, in: cal) }
            var it = RecurrenceSet(dtstart: start, rule: rr, zone: zone).occurrences.makeIterator()
            var n = 0
            while n < 20, it.next() != nil { n += 1 }
        }
    }

    func testMutatedDocumentsNeverTrap() {
        let env = ProcessInfo.processInfo.environment
        let cases = env["ICAL_FUZZ_CASES"].flatMap { Int($0) } ?? 300
        let seed = env["ICAL_FUZZ_SEED"].flatMap { UInt64($0) } ?? 0xF022
        let seeds = Self.corpus()
        XCTAssertGreaterThan(seeds.count, 20)
        var g = SplitMix64(seed: seed)
        var parsed = 0
        for i in 0..<cases {
            let input = mutate(g.pick(seeds), &g)
            if env["ICAL_FUZZ_TRACE"] != nil { print("FUZZ", i) }
            guard let cal = try? ICALendar.Calendar.parse(input) else { continue }
            parsed += 1
            exercise(cal)
        }
        if env["ICAL_FUZZ_CASES"] != nil { print("FUZZ parsed \(parsed) of \(cases), seed \(seed)") }
    }

    func testRandomRulesNeverTrap() {
        let env = ProcessInfo.processInfo.environment
        let cases = env["ICAL_FUZZ_CASES"].flatMap { Int($0) } ?? 300
        var g = SplitMix64(seed: env["ICAL_FUZZ_SEED"].flatMap { UInt64($0) } ?? 0x2217)
        let names = ["INTERVAL", "COUNT", "BYSECOND", "BYMINUTE", "BYHOUR", "BYMONTH", "BYMONTHDAY",
                     "BYYEARDAY", "BYWEEKNO", "BYSETPOS", "BYDAY", "WKST", "UNTIL"]
        let values = Self.inserts.filter { !$0.contains("\r") && !$0.contains("\n") }
            + ["1", "2", "53", "-53", "60", "1MO", "+5FR", "-1SU", "53MO", "SU", "20240101T000000Z", "19700101"]
        for i in 0..<cases {
            var parts = ["FREQ=" + g.pick(Recur.Freq.allCases).rawValue]
            for _ in 0..<g.int(0...4) {
                let vs = (0..<g.int(1...3)).map { _ in g.pick(values) }
                parts.append(g.pick(names) + "=" + vs.joined(separator: ","))
            }
            guard let rule = Recur.parse(parts.joined(separator: ";")) else { continue }
            if env["ICAL_FUZZ_TRACE"] != nil { print("RULE", i, rule) }
            _ = try? rule.validate()
            let start = g.pick(["00000101T000000", "19691231T235959", "20240229T120000", "99991231T235959"])
            var it = RecurrenceEngine(rule: rule, dtstart: ICalDateTime.parse(start)!).occurrences.makeIterator()
            var n = 0
            while n < 10, it.next() != nil { n += 1 }
        }
    }
}
