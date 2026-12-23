import Foundation
import XCTest
@testable import ICALendar

/// Rules, recurrence sets, and time zones against RFC 5545.
final class ReviewRecurrenceTests: XCTestCase {
    private typealias Calendar = ICALendar.Calendar

    private func dates(_ rule: String, _ start: String, zone: ResolvedZone? = nil, limit: Int = 10) throws -> [String] {
        let engine = RecurrenceEngine(rule: try XCTUnwrap(Recur.parse(rule)), dtstart: ICalDateTime.parse(start)!, zone: zone)
        return engine.occurrences.prefix(limit).map(\.description)
    }

    // MARK: - Rules

    /// UNTIL is a DATE for an all-day event. It was ignored, and the rule had
    /// no end.
    func testUntilWithADate() throws {
        XCTAssertEqual(try dates("FREQ=DAILY;UNTIL=20260103", "20260101T000000"),
                       ["20260101T000000", "20260102T000000", "20260103T000000"])
        XCTAssertEqual(try dates("FREQ=DAILY;UNTIL=20260102", "20260101T090000"), ["20260101T090000", "20260102T090000"])
    }

    func testABadEndIsNotAnEndlessRule() throws {
        for part in ["UNTIL=2026", "UNTIL=", "COUNT=x", "COUNT=-1", "COUNT=99999999999999999999", "COUNT=0", "COUNT=1,2"] {
            XCTAssertEqual(try dates("FREQ=DAILY;\(part)", "20260101T000000"), [], part)
        }
    }

    func testRulesInLowerCase() throws {
        XCTAssertEqual(try dates("freq=weekly;byday=mo;wkst=su;count=2", "20260105T090000"),
                       ["20260105T090000", "20260112T090000"])
    }

    func testRulesOfRFC7529ThatAreNotSupportedAreNotGuessed() throws {
        XCTAssertEqual(try dates("RSCALE=CHINESE;FREQ=YEARLY", "20260101T000000"), [])
        XCTAssertEqual(try dates("RSCALE=GREGORIAN;FREQ=YEARLY;SKIP=FORWARD", "20260101T000000"), [])
        XCTAssertEqual(try dates("RSCALE=GREGORIAN;FREQ=YEARLY;SKIP=OMIT;COUNT=1", "20260101T000000"), ["20260101T000000"])
        XCTAssertThrowsError(try Recur.parse("RSCALE=CHINESE;FREQ=YEARLY")!.validate()) {
            XCTAssertEqual($0 as? RecurError, .unsupported(part: "RSCALE", value: "CHINESE"))
        }
    }

    func testCombinationsThatRFC5545RulesOut() {
        for (rule, part) in [("FREQ=DAILY;COUNT=1;UNTIL=20260101", "UNTIL"), ("FREQ=DAILY;COUNT=1;COUNT=2", "COUNT"),
                             ("FREQ=MONTHLY;BYSETPOS=1", "BYSETPOS"), ("FREQ=MONTHLY;BYWEEKNO=1", "BYWEEKNO"),
                             ("FREQ=DAILY;BYYEARDAY=1", "BYYEARDAY"), ("FREQ=WEEKLY;BYMONTHDAY=1", "BYMONTHDAY")] {
            XCTAssertThrowsError(try Recur.parse(rule)!.validate(), rule) {
                XCTAssertEqual($0 as? RecurError, .notAllowed(part: part), rule)
            }
        }
        for rule in ["FREQ=WEEKLY;BYDAY=1MO", "FREQ=YEARLY;BYWEEKNO=1;BYDAY=1MO"] {
            XCTAssertThrowsError(try Recur.parse(rule)!.validate(), rule)
        }
    }

    func testTypedRules() throws {
        let rule = Recur(freq: .monthly, interval: 2, untilDate: ICalDate(year: 2026, month: 12, day: 31),
                         byDay: [.init(ordinal: -1, weekday: 5), .init(ordinal: nil, weekday: 0)], bySetPos: [1], wkst: 0)
        XCTAssertEqual(rule.description, "FREQ=MONTHLY;INTERVAL=2;UNTIL=20261231;BYDAY=-1FR,SU;BYSETPOS=1;WKST=SU")
        XCTAssertNoThrow(try rule.validate())
        XCTAssertEqual(Recur.parse(rule.description), rule)
        XCTAssertEqual(Recur(freq: .daily, parts: [.init(name: "COUNT", values: ["1"])]).description, "FREQ=DAILY;COUNT=1")
    }

    /// 1965 has 52 weeks, so January 1 and 2, 1966 are not in a week 53, and
    /// 1970's December 31 is in the last week of a year with 53.
    func testWeek53() throws {
        XCTAssertEqual(try dates("FREQ=YEARLY;BYWEEKNO=53;BYDAY=TH", "19650101T000000", limit: 3),
                       ["19701231T000000", "19761230T000000", "19811231T000000"])
        XCTAssertEqual(try dates("FREQ=YEARLY;BYWEEKNO=53;BYDAY=SA", "19660101T000000", limit: 1), ["19710102T000000"])
    }

    func testALeapSecondIsTheSecondBefore() throws {
        XCTAssertEqual(try dates("FREQ=DAILY;COUNT=2;BYSECOND=60,59", "20260101T000060"), ["20260101T000059", "20260102T000059"])
    }

    /// Up to 31 million candidates in one year: they can't all be in memory.
    func testARuleWithEverySecondOfAYear() throws {
        let sixty = (0..<60).map(String.init).joined(separator: ",")
        let rule = "FREQ=YEARLY;BYDAY=MO,TU,WE,TH,FR,SA,SU;BYHOUR=\((0..<24).map(String.init).joined(separator: ","))"
            + ";BYMINUTE=\(sixty);BYSECOND=\(sixty)"
        XCTAssertEqual(try dates(rule, "20261231T235958", limit: 3), ["20261231T235958", "20261231T235959", "20270101T000000"])
        XCTAssertEqual(try dates(rule + ";BYSETPOS=-1", "20260101T000000", limit: 2), ["20261231T235959", "20271231T235959"])
    }

    func testAnOccurrenceOfAUTCRuleIsInUTC() throws {
        XCTAssertEqual(try dates("FREQ=DAILY;COUNT=2", "20260101T090000Z"), ["20260101T090000Z", "20260102T090000Z"])
    }

    // MARK: - Sets

    func testADateThatIsThereTwiceIsOneOccurrence() {
        let one = ICalDateTime.parse("20260101T090000")!, two = ICalDateTime.parse("20260105T090000")!
        XCTAssertEqual(Array(RecurrenceSet(dtstart: one, rdates: [two, two, one]).occurrences).map(\.local), [one, two])
    }

    private let zone = """
        BEGIN:VTIMEZONE
        TZID:Office
        BEGIN:STANDARD
        DTSTART:16010101T030000
        TZOFFSETFROM:+0200
        TZOFFSETTO:+0100
        RRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10
        END:STANDARD
        BEGIN:DAYLIGHT
        DTSTART:16010101T020000
        TZOFFSETFROM:+0100
        TZOFFSETTO:+0200
        RRULE:FREQ=YEARLY;BYDAY=-1SU;BYMONTH=3
        END:DAYLIGHT
        END:VTIMEZONE
        """

    private func calendar(_ body: String) throws -> Calendar {
        try Calendar.parse("BEGIN:VCALENDAR\n" + body + "\nEND:VCALENDAR\n")
    }

    func testComponentsWithTheirOccurrences() throws {
        let calendar = try calendar(zone + """

            BEGIN:VEVENT
            UID:a
            DTSTART;TZID=Office:20260323T090000
            RRULE:FREQ=WEEKLY;COUNT=5
            EXDATE:20260330T070000Z
            RDATE;TZID=America/New_York:20260401T050000
            END:VEVENT
            BEGIN:VEVENT
            UID:a
            RECURRENCE-ID;TZID=Office:20260406T090000
            DTSTART;TZID=Office:20260407T100000
            SUMMARY:Moved
            END:VEVENT
            BEGIN:VEVENT
            UID:a
            RECURRENCE-ID:20260413T070000Z
            DTSTART;TZID=Office:20260413T090000
            STATUS:CANCELLED
            END:VEVENT
            BEGIN:VEVENT
            UID:b
            DTSTART;VALUE=DATE:20260101
            RRULE:FREQ=DAILY;UNTIL=20260102
            END:VEVENT
            BEGIN:VEVENT
            UID:c
            RECURRENCE-ID;TZID=Office:20260406T090000
            DTSTART;TZID=Office:20260407T100000
            END:VEVENT
            """)
        let events = calendar.recurringComponents()
        XCTAssertEqual(events.map { $0.recurrence.occurrences.map(\.description) }, [
            ["20260323T080000Z", "20260401T090000Z", "20260407T080000Z", "20260420T070000Z"],
            ["20260101T000000", "20260102T000000"], ["20260407T080000Z"],
        ])
        XCTAssertEqual(events[0].recurrence.occurrences.map { events[0].component(for: $0).property("SUMMARY")?.value },
                       [nil, nil, "Moved", nil])
        let alone = try XCTUnwrap(RecurrenceSet(events[1].component, zones: CalendarTimeZones(calendar)))
        XCTAssertEqual(alone.occurrences.map(\.description), ["20260101T000000", "20260102T000000"])
    }

    // MARK: - Time zones

    private func office() throws -> ResolvedZone {
        try XCTUnwrap(CalendarTimeZones(calendar(zone)).zone("Office"))
    }

    private func utc(_ zone: ResolvedZone, _ local: String) -> String {
        ICalDateTime(wallSeconds: Int(zone.utc(fromLocal: ICalDateTime.parse(local)!).timeIntervalSince1970), kind: .utc).description
    }

    /// RFC 5545 section 3.3.5: the first of two times, and the offset before a
    /// gap. East of Greenwich, the second of the two was taken.
    func testOverlapAndGapEastAndWest() throws {
        for zone in [try office(), ResolvedZone(TimeZone(identifier: "Europe/Berlin")!)] {
            XCTAssertEqual(utc(zone, "20261025T023000"), "20261025T003000Z")
            XCTAssertEqual(utc(zone, "20261025T030000"), "20261025T020000Z")
            XCTAssertEqual(utc(zone, "20260329T023000"), "20260329T013000Z")
            XCTAssertFalse(zone.existsLocal(ICalDateTime.parse("20260329T023000")!))
            XCTAssertTrue(zone.existsLocal(ICalDateTime.parse("20260329T030000")!))
            XCTAssertTrue(zone.existsLocal(ICalDateTime.parse("20261025T023000")!))
        }
        // The two examples in the RFC.
        let newYork = ResolvedZone(TimeZone(identifier: "America/New_York")!)
        XCTAssertEqual(utc(newYork, "20071104T013000"), "20071104T053000Z")
        XCTAssertEqual(utc(newYork, "20070311T023000"), "20070311T073000Z")
    }

    func testRulesOfAZoneBeyondTheTable() throws {
        let office = try office()
        for (instant, offset) in [("17500701T000000Z", 7200), ("17500101T000000Z", 3600), ("19000701T000000Z", 7200),
                                  ("21001231T000000Z", 3600), ("21010101T000000Z", 3600), ("21010701T000000Z", 7200),
                                  ("26001201T000000Z", 3600), ("15000101T000000Z", 7200)] {
            let date = Date(timeIntervalSince1970: TimeInterval(ICalDateTime.parse(instant)!.wallSeconds))
            XCTAssertEqual(office.offset(atUTC: date), offset, instant)
        }
    }

    /// Two BYMONTH values, COUNT, and RDATE in the parts of a zone.
    func testEveryKindOfOnset() throws {
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("Z", in: calendar("""
            BEGIN:VTIMEZONE
            TZID:Z
            BEGIN:STANDARD
            DTSTART:20000101T000000
            TZOFFSETFROM:+0100
            TZOFFSETTO:+0000
            RRULE:FREQ=YEARLY;BYMONTH=4,10;BYMONTHDAY=1;COUNT=4
            RDATE:20100101T000000,20110101T000000Z
            END:STANDARD
            BEGIN:DAYLIGHT
            DTSTART:20000301T000000
            TZOFFSETFROM:+0000
            TZOFFSETTO:+0100
            RDATE:20000801T000000,20010901T000000,20030901T000000,20101231T000000
            END:DAYLIGHT
            END:VTIMEZONE
            """)))
        for (instant, offset) in [("19990101T000000Z", 3600), ("20000201T000000Z", 0), ("20000302T000000Z", 3600),
                                  ("20000402T000000Z", 0), ("20000802T000000Z", 3600), ("20001002T000000Z", 0),
                                  ("20010902T000000Z", 3600), ("20011002T000000Z", 0), ("20031101T000000Z", 3600),
                                  ("20091231T225959Z", 3600), ("20091231T230000Z", 0), ("20101231T000000Z", 3600),
                                  ("20110101T000000Z", 0)] {
            let date = Date(timeIntervalSince1970: TimeInterval(ICalDateTime.parse(instant)!.wallSeconds))
            XCTAssertEqual(zone.offset(atUTC: date), offset, instant)
        }
    }

    func testNamesFromARegistry() throws {
        let zones = CalendarTimeZones(try calendar("X:1"))
        XCTAssertNotNil(zones.zone("/example.com/20260101/Europe/Berlin"))
        XCTAssertNotNil(zones.zone("/example.com/America/Argentina/Buenos_Aires"))
        XCTAssertNil(zones.zone("/example.com/Nowhere"))
    }

    /// A rule for every second in a zone, and a date far from any calendar.
    func testHostileZones() throws {
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("Z", in: calendar("""
            BEGIN:VTIMEZONE
            TZID:Z
            BEGIN:STANDARD
            DTSTART:20000229T000000
            TZOFFSETTO:+0100
            RRULE:FREQ=SECONDLY
            RRULE:FREQ=YEARLY
            END:STANDARD
            END:VTIMEZONE
            """)))
        for seconds in [Double.infinity, -.infinity, .nan, 1e300, 4_107_542_400, 5e9] {
            _ = zone.local(fromUTC: Date(timeIntervalSince1970: seconds))
        }
    }
}
