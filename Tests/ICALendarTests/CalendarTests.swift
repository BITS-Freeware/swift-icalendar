import XCTest
@testable import ICALendar

final class CalendarTests: XCTestCase {
    // RFC 5545 section 3.8.1 example.
    let simple = """
    BEGIN:VCALENDAR
    PRODID:-//hacksw/handcal//EN
    VERSION:2.0
    BEGIN:VEVENT
    DTSTAMP:19980130T134500Z
    DTSTART:19980130T120000Z
    DTEND:19980130T130000Z
    SUMMARY:Handwritten
    UID:19980130T120000Z-123401@foo.net
    END:VEVENT
    END:VCALENDAR
    """

    func testParseStructure() throws {
        let cal = try ICalCalendar.parse(simple)
        XCTAssertEqual(cal.root.name, "VCALENDAR")
        XCTAssertEqual(cal.root.property("VERSION")?.value, "2.0")
        let event = cal.root.component("VEVENT")
        XCTAssertEqual(event?.property("SUMMARY")?.value, "Handwritten")
        XCTAssertEqual(event?.property("DTSTART")?.value, "19980130T120000Z")
    }

    func testRoundTripStable() throws {
        let cal = try ICalCalendar.parse(simple)
        let once = cal.serialized
        let again = try ICalCalendar.parse(once)
        XCTAssertEqual(again.serialized, once)
    }

    func testSerializedUsesCRLF() throws {
        let cal = try ICalCalendar.parse(simple)
        XCTAssertTrue(cal.serialized.contains("\r\n"))
        XCTAssertFalse(cal.serialized.contains("\n") && !cal.serialized.contains("\r\n"))
    }

    func testFoldingRoundTrip() throws {
        // A long SUMMARY that will be folded on output.
        let long = String(repeating: "word ", count: 20)
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        BEGIN:VEVENT
        SUMMARY:\(long)
        END:VEVENT
        END:VCALENDAR
        """
        let cal = try ICalCalendar.parse(text)
        let out = cal.serialized
        // The folded output must not contain a physical line over 75 octets.
        for line in out.components(separatedBy: "\r\n") {
            XCTAssertLessThanOrEqual(line.utf8.count, 75)
        }
        // And it must parse back to the same logical value.
        let again = try ICalCalendar.parse(out)
        XCTAssertEqual(
            again.root.component("VEVENT")?.property("SUMMARY")?.value,
            long
        )
    }

    func testNestedTimezone() throws {
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        BEGIN:VTIMEZONE
        TZID:America/New_York
        BEGIN:STANDARD
        DTSTART:19701101T020000
        TZOFFSETFROM:-0400
        TZOFFSETTO:-0500
        TZNAME:EST
        END:STANDARD
        BEGIN:DAYLIGHT
        DTSTART:19700301T020000
        TZOFFSETFROM:-0500
        TZOFFSETTO:-0400
        TZNAME:EDT
        END:DAYLIGHT
        END:VTIMEZONE
        END:VCALENDAR
        """
        let cal = try ICalCalendar.parse(text)
        let tz = cal.root.component("VTIMEZONE")
        XCTAssertEqual(tz?.property("TZID")?.value, "America/New_York")
        XCTAssertEqual(tz?.component("STANDARD")?.property("TZOFFSETTO")?.value, "-0500")
        XCTAssertEqual(tz?.component("DAYLIGHT")?.property("TZNAME")?.value, "EDT")
        // Round-trips.
        let again = try ICalCalendar.parse(cal.serialized)
        XCTAssertEqual(again.serialized, cal.serialized)
    }

    func testUnknownXPropertyKept() throws {
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        X-CUSTOM:hello
        BEGIN:VEVENT
        X-FOO:bar
        END:VEVENT
        END:VCALENDAR
        """
        let cal = try ICalCalendar.parse(text)
        XCTAssertEqual(cal.root.property("X-CUSTOM")?.value, "hello")
        XCTAssertEqual(cal.root.component("VEVENT")?.property("X-FOO")?.value, "bar")
        XCTAssertEqual(try ICalCalendar.parse(cal.serialized).serialized, cal.serialized)
    }

    func testMismatchedEndThrows() {
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        END:VEVENT
        """
        XCTAssertThrowsError(try ICalCalendar.parse(text))
    }

    func testMissingBeginThrows() {
        XCTAssertThrowsError(try ICalCalendar.parse("VERSION:2.0"))
    }
}
