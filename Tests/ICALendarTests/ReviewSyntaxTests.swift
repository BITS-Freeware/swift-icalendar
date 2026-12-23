import XCTest
@testable import ICALendar

/// Content lines, values, the builder, and the validator against RFC 5545.
final class ReviewSyntaxTests: XCTestCase {

    private func event(_ lines: String...) throws -> ICalComponent {
        let text = (["BEGIN:VCALENDAR", "BEGIN:VEVENT"] + lines + ["END:VEVENT", "END:VCALENDAR"]).joined(separator: "\r\n")
        return try XCTUnwrap(ICalCalendar.parse(text).root.component("VEVENT"))
    }

    // MARK: - Content lines

    /// RFC 5545 section 3.1: a line can be folded in the middle of a character.
    func testFoldInsideACharacter() throws {
        let bytes = Array("BEGIN:VCALENDAR\r\nX-A:".utf8) + [0xC3] + Array("\r\n ".utf8) + [0xA9]
            + Array("\r\nEND:VCALENDAR\r\n".utf8)
        XCTAssertEqual(try ICalCalendar.parse(utf8: bytes).root.property("X-A")?.value, "é")
    }

    func testFoldKeepsCharactersWholeWithinTheLimit() {
        for limit in [1, 5, 6, 75] {
            let line = "X:" + String(repeating: "aé€😀", count: 40)
            let folded = Fold.fold(line, limit: limit)
            XCTAssertEqual(Unfold.unfold(folded), [line])
            XCTAssertTrue(folded.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= max(limit, 5) })
        }
    }

    /// A combining mark after a separator is part of the same `Character`.
    func testCombiningMarksDoNotHideSyntax() throws {
        let property = try XCTUnwrap(PropertyParser.parse("X-A;P=\"a\u{301}\":\u{301}b"))
        XCTAssertEqual(property.value, "\u{301}b")
        XCTAssertEqual(property.parameterValue("p"), "a\u{301}")
        XCTAssertEqual(TextEscape.escape(";\u{301},\u{301}"), "\\;\u{301}\\,\u{301}")
        XCTAssertEqual(TextEscape.unescape("\\n\u{301}"), "\n\u{301}")
        XCTAssertEqual(ICalProperty.Parameter(name: "P", values: ["a:\u{301}"]).description, "P=\"a:\u{301}\"")
    }

    func testCapitalNEscapeIsANewline() {
        XCTAssertEqual(TextEscape.unescape("a\\Nb\\\\n"), "a\nb\\n")
    }

    /// RFC 6868: a quote and a line break in a parameter value.
    func testParameterValueEscapes() throws {
        let property = ICalProperty(name: "ATTENDEE", parameters: [.init(name: "CN", values: ["A \"B\" ^ C\nD", "e"])],
                                value: "mailto:alice@example.com")
        XCTAssertEqual(property.serialized, "ATTENDEE;CN=A ^'B^' ^^ C^nD,e:mailto:alice@example.com")
        XCTAssertEqual(PropertyParser.parse(property.serialized), property)
        XCTAssertEqual(PropertyParser.parse("X;P=a^b^:v")?.parameterValue("P"), "a^b^")
    }

    func testNothingCanAddALine() throws {
        var event = ICalComponent(name: "VEVENT\r\nX:1")
        event.items = [
            .property(ICalProperty(name: "A\r\nB:c;d", parameters: [.init(name: "P\nQ=;", values: ["x\r\nEND:VEVENT"])],
                               value: "one\r\nEND:VEVENT\rtwo\u{0}")),
            .property(ICalProperty(name: "END", value: "VEVENT")),
        ]
        let text = ICalCalendar(root: ICalComponent(name: "VCALENDAR", items: [.component(event)])).serialized
        XCTAssertEqual(text, "BEGIN:VCALENDAR\r\nBEGIN:VEVENT--X:1\r\n"
            + "A--B-c-d;P-Q--=\"x^nEND:VEVENT\":one\\nEND:VEVENT\\ntwo\r\n"
            + "X-END:VEVENT\r\nEND:VEVENT--X:1\r\nEND:VCALENDAR\r\n")
    }

    func testStrictParsingRefusesBadNamesAndControlCharacters() {
        for line in ["B@D:1", ":1", "X-A:\u{1}", "X-A;\"P\"=1:2", "END;X=1:VCALENDAR"] {
            let text = "BEGIN:VCALENDAR\r\n\(line)\r\nEND:VCALENDAR\r\n"
            XCTAssertThrowsError(try ICalCalendar.parse(text, strict: true), line)
            XCTAssertNoThrow(try ICalCalendar.parse(text), line)
        }
    }

    func testNamesAreFoundInAnyCaseAndSpacesAtTheEndAreIgnored() throws {
        let calendar = try ICalCalendar.parse("BEGIN:VCALENDAR \r\nX-a;tzid=B:1\r\nEND:VCALENDAR\t\r\n", strict: true)
        XCTAssertEqual(calendar.root.property("x-A")?.tzid, "B")
        XCTAssertEqual(calendar.root.properties("X-a").count, 1)
    }

    // MARK: - Values

    /// `PT0S` is the trigger of an alarm at the start of an event.
    func testZeroDurations() {
        for text in ["PT0S", "-PT0M", "P0D", "+PT0S", "P0W"] { XCTAssertNotNil(ICalDuration.parse(text), text) }
        XCTAssertEqual(ICalDuration().description, "PT0S")
        XCTAssertEqual(ICalDuration.parse(ICalDuration().description), ICalDuration())
    }

    func testDurationsAreWrittenAsRFC5545Allows() {
        XCTAssertEqual(ICalDuration(hours: 1, seconds: 5).description, "PT1H0M5S")
        XCTAssertEqual(ICalDuration(weeks: 1, days: 2).description, "P9D")
        XCTAssertEqual(ICalDuration(weeks: 2).description, "P2W")
        XCTAssertEqual(ICalDuration(weeks: 1, hours: 1).description, "P7DT1H")
        for bad in ["P1D2D", "PT1S2H", "P1DT", "PT", "P1H", "P1M1Y", "PT1.5S", "P-1D", "p1d", "PT5M ", "PTT1S",
                    "P99999999999999999999D"] {
            XCTAssertNil(ICalDuration.parse(bad), bad)
        }
    }

    func testFloatsHaveNoExponent() {
        XCTAssertEqual(ICalValue.Float(1e20).description, "100000000000000000000.0")
        XCTAssertEqual(ICalValue.Float(-1.5e-7).description, "-0.00000015")
        XCTAssertEqual(ICalValue.Float(1.25e17).description, "125000000000000000.0")
        XCTAssertEqual(ICalValue.Float(.infinity).description, "0.0")
        for bad in ["1e5", "0x1p3", "1.", ".5", "inf", "nan", " 1", "+-1", "1.2.3", ""] {
            XCTAssertNil(ICalValue.Float.parse(bad), bad)
        }
        for value in [5e-324, 1.7976931348623157e308, 0.1, -123456.789] {
            XCTAssertEqual(ICalValue.Float.parse(ICalValue.Float(value).description)?.value, value)
        }
    }

    func testBinaryNeedsWholeGroups() {
        for bad in ["Y", "YQ", "YWI", "YQ=", "Y==="] { XCTAssertNil(ICalValue.Binary.parse(bad), bad) }
    }

    func testOffsets() {
        XCTAssertEqual(ICalUTCOffset.parse("-0000")?.seconds, 0)
        XCTAssertEqual(ICalUTCOffset(seconds: -(5 * 3600 + 17)).description, "-050017")
        XCTAssertNil(ICalUTCOffset.parse("+010060"))
    }

    func testListsAndStructures() throws {
        let event = try event("CATEGORIES:A\\,B,C", "GEO:37.4;-122.1", "RDATE;VALUE=DATE:20260101,x,20260102",
                              "RDATE;VALUE=PERIOD:20260101T100000Z/PT1H")
        XCTAssertEqual(event.property("CATEGORIES")?.textList, ["A,B", "C"])
        XCTAssertEqual(event.property("GEO")?.textComponents, ["37.4", "-122.1"])
        XCTAssertEqual(event.properties("RDATE").map { $0.starts.map(\.description) },
                       [["20260101T000000", "20260102T000000"], ["20260101T100000Z"]])
    }

    func testImpossibleDatesDoNotTrap() {
        XCTAssertFalse(ICalDate(year: 2026, month: 13, day: 1).isValid)
        XCTAssertFalse(ICalDate(year: 2026, month: 2, day: 29).isValid)
        for month in [Int](-1...14) { _ = Gregorian.dayOfYear(year: 2026, month: month, day: 1) }
        let start = ICalDateTime(date: ICalDate(year: 2026, month: 13, day: 1),
                                 time: ICalTime(hour: 0, minute: 0, second: 0), kind: .floating)
        for freq in Recur.Freq.allCases {
            XCTAssertNil(RecurrenceEngine(rule: Recur(freq: freq), dtstart: start).occurrences.first { _ in true })
        }
    }

    // MARK: - Builder

    /// Without `VALUE=DATE`, a DATE is an error in a property that is a
    /// DATE-TIME by default (RFC 5545 section 3.2.20).
    func testAllDayEventsSayThatTheyHaveDates() {
        let day = ICalDate(year: 2026, month: 1, day: 15)
        let event = ComponentBuilder("VEVENT").dtstart(day).dtend(day).exdate([day, day])
        XCTAssertEqual(event.component.serialized, """
            BEGIN:VEVENT
            DTSTART;VALUE=DATE:20260115
            DTEND;VALUE=DATE:20260115
            EXDATE;VALUE=DATE:20260115,20260115
            END:VEVENT

            """.replacingOccurrences(of: "\n", with: "\r\n"))
    }

    func testBuilderWritesListsZonesAndRelations() {
        let utc = ICalDateTime.parse("20260115T090000Z")!, local = ICalDateTime.parse("20260115T090000")!
        let event = ComponentBuilder("VEVENT").dtstart(utc, tzid: "Europe/Berlin").rdate([local], tzid: "Europe/Berlin")
            .exdate([utc], tzid: "X").exdate([ICalDate]()).categories(["a,b", "c"]).relatedTo("x;y", type: "CHILD")
            .freeBusy([ICalPeriod(start: utc, duration: ICalDuration(hours: 1))]).trigger(ICalDuration())
        XCTAssertEqual(event.component.properties.map(\.serialized), [
            "DTSTART:20260115T090000Z", "RDATE;TZID=Europe/Berlin:20260115T090000", "EXDATE:20260115T090000Z",
            "CATEGORIES:a\\,b,c", "RELATED-TO;RELTYPE=CHILD:x\\;y", "FREEBUSY;FBTYPE=BUSY:20260115T090000Z/PT1H",
            "TRIGGER:PT0S",
        ])
    }

    // MARK: - Validator

    private func issues(_ body: String..., calendar: [String] = []) throws -> [String] {
        let lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Example//EN"] + calendar + body + ["END:VCALENDAR"]
        return CalendarValidator.validate(try ICalCalendar.parse(lines.joined(separator: "\r\n"))).map { $0.property ?? $0.path }
    }

    private func eventIssues(_ lines: String...) throws -> [String] {
        try issues((["BEGIN:VEVENT", "UID:a", "DTSTAMP:20260101T000000Z"] + lines + ["END:VEVENT"]).joined(separator: "\r\n"))
    }

    /// Every valid VTIMEZONE was reported, because its STANDARD and DAYLIGHT
    /// were looked for among the properties.
    func testAValidTimeZoneHasNoIssues() throws {
        let zone = """
            BEGIN:VTIMEZONE
            TZID:X
            BEGIN:STANDARD
            DTSTART:19701101T020000
            TZOFFSETFROM:-0400
            TZOFFSETTO:-0500
            RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU;UNTIL=20301101T060000Z
            END:STANDARD
            END:VTIMEZONE
            """
        XCTAssertEqual(try issues(zone), [])
        XCTAssertEqual(try issues(zone.replacingOccurrences(of: "060000Z", with: "060000")), ["RRULE"])
        XCTAssertEqual(try issues(zone.replacingOccurrences(of: "-0500", with: "-0000")),
                       ["TZOFFSETTO"])
    }

    func testValidatorChecksValues() throws {
        let start = "DTSTART:20260115T090000Z"
        XCTAssertEqual(try eventIssues(start, "SUMMARY:a\\, b\\; c\\n d\\\\", "GEO:37.4;-122.1", "PRIORITY:9",
                                       "TRANSP:opaque", "STATUS:CONFIRMED", "CATEGORIES:A,B", "X-A:;,\\"), [])
        for (line, name) in [
            ("SUMMARY:a, b", "SUMMARY"), ("SUMMARY:a\\q", "SUMMARY"), ("SUMMARY:a\\", "SUMMARY"), ("GEO:1,2", "GEO"),
            ("GEO:91;0", "GEO"), ("PRIORITY:10", "PRIORITY"), ("STATUS:DONE", "STATUS"), ("SEQUENCE:-1", "SEQUENCE"),
            ("DURATION:P1W2D", "DURATION"), ("DURATION:-PT1H", "DURATION"), ("CREATED:20260101T000000", "CREATED"),
            ("RRULE:FREQ=DAILY;COUNT=x", "RRULE"), ("RRULE:X", "RRULE"), ("RRULE:FREQ=DAILY;UNTIL=20270101", "RRULE"),
            ("RRULE:FREQ=DAILY;UNTIL=20270101T000000", "RRULE"), ("EXDATE:20260101", "EXDATE"),
            ("RDATE;TZID=Nowhere:20260101T000000", "RDATE"), ("DTEND:20260115T090000Z", "DTEND"),
            ("DTEND;VALUE=DATE:20260116", "DTEND"), ("DTEND:20260115T100000", "DTEND"), ("X_A:1", "X_A"),
        ] {
            XCTAssertEqual(try eventIssues(start, line), [name], line)
        }
        XCTAssertEqual(try eventIssues("DTSTART:20260115"), ["DTSTART"])
        XCTAssertEqual(try eventIssues("DTSTART;VALUE=DATE:20260115", "DURATION:PT1H"), ["DURATION"])
        XCTAssertEqual(try eventIssues("DTSTART;VALUE=DATE:20260115", "RRULE:FREQ=DAILY;UNTIL=20270101"), [])
        XCTAssertEqual(try eventIssues("DTSTART;TZID=/example.com/X:20260115T090000"), [])
    }

    func testValidatorChecksStructure() throws {
        XCTAssertEqual(try issues(), ["VCALENDAR"])
        XCTAssertEqual(try issues("BEGIN:VEVENT\r\nUID:a\r\nDTSTAMP:20260101T000000Z\r\nEND:VEVENT", calendar: ["METHOD:CANCEL"]), [])
        XCTAssertEqual(try issues("BEGIN:VALARM\r\nACTION:AUDIO\r\nTRIGGER:-PT0S\r\nREPEAT:2\r\nEND:VALARM"),
                       ["VCALENDAR/VALARM[0]", "DURATION"])
        XCTAssertEqual(try issues("BEGIN:VTODO\r\nUID:a\r\nDTSTAMP:20260101T000000Z\r\nDURATION:PT1H\r\nEND:VTODO"), ["DTSTART"])
        XCTAssertEqual(try eventIssues("DTSTART:20260115T090000Z", "COMMENT:a", "COMMENT:b", "CATEGORIES:a", "CATEGORIES:b"), [])
    }
}
