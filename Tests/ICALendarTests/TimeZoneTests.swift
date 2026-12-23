import XCTest
@testable import ICALendar

final class TimeZoneTests: XCTestCase {
    // RFC 5545 section 3.6.2 example (US-Eastern).
    let usEastern = """
    BEGIN:VTIMEZONE
    TZID:US-Eastern
    BEGIN:STANDARD
    DTSTART:19701101T020000
    RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU
    TZOFFSETFROM:-0400
    TZOFFSETTO:-0500
    TZNAME:EST
    END:STANDARD
    BEGIN:DAYLIGHT
    DTSTART:19700301T020000
    RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU
    TZOFFSETFROM:-0500
    TZOFFSETTO:-0400
    TZNAME:EDT
    END:DAYLIGHT
    END:VTIMEZONE
    """

    let berlin = """
    BEGIN:VTIMEZONE
    TZID:Europe/Berlin
    BEGIN:STANDARD
    DTSTART:19961027T020000
    RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU
    TZOFFSETFROM:+0200
    TZOFFSETTO:+0100
    TZNAME:CET
    END:STANDARD
    BEGIN:DAYLIGHT
    DTSTART:19810329T010000
    RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU
    TZOFFSETFROM:+0100
    TZOFFSETTO:+0200
    TZNAME:CEST
    END:DAYLIGHT
    END:VTIMEZONE
    """

    let sydney = """
    BEGIN:VTIMEZONE
    TZID:Australia/Sydney
    BEGIN:STANDARD
    DTSTART:19700405T030000
    RRULE:FREQ=YEARLY;BYMONTH=4;BYDAY=1SU
    TZOFFSETFROM:+1100
    TZOFFSETTO:+1000
    TZNAME:AEST
    END:STANDARD
    BEGIN:DAYLIGHT
    DTSTART:19701004T020000
    RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=1SU
    TZOFFSETFROM:+1000
    TZOFFSETTO:+1100
    TZNAME:AEDT
    END:DAYLIGHT
    END:VTIMEZONE
    """

    private func calendar(_ vtz: String) -> ICALendar.Calendar {
        let text = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" + vtz + "\r\nEND:VCALENDAR"
        return try! ICALendar.Calendar.parse(text)
    }

    private func epoch(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = min; c.second = 0
        c.timeZone = TimeZone(identifier: "UTC")
        return Foundation.Calendar(identifier: .gregorian).date(from: c)!
    }

    func testOffsetWinter() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-01-15 is EST (-5).
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 1, 15, 12)), -5 * 3600)
    }

    func testOffsetSummer() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-07-15 is EDT (-4).
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 7, 15, 12)), -4 * 3600)
    }

    func testOffsetTransition() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-03-08 07:00 UTC is the spring-forward instant.
        // Just before: EST (-5). Just after: EDT (-4).
        let before = epoch(1998, 3, 8, 6, 59)
        let after = epoch(1998, 3, 8, 7, 0)
        XCTAssertEqual(zone.offset(atUTC: before), -5 * 3600)
        XCTAssertEqual(zone.offset(atUTC: after), -4 * 3600)
    }

    func testLocalToUTCNormal() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-01-15 12:00 EST = 17:00 UTC.
        let local = try XCTUnwrap(ICalDateTime.parse("19980115T120000"))
        XCTAssertEqual(zone.utc(fromLocal: local), epoch(1998, 1, 15, 17))
    }

    func testLocalToUTCGap() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-03-08 02:30 does not exist (gap 02:00-03:00).
        // RFC 5545 section 3.3.5 uses the offset before the gap, so it is
        // 02:30 EST = 07:30 UTC, which the clock shows as 03:30 EDT.
        let local = try XCTUnwrap(ICalDateTime.parse("19980308T023000"))
        XCTAssertEqual(zone.utc(fromLocal: local), epoch(1998, 3, 8, 7, 30))
    }

    func testLocalToUTCOverlap() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-11-01 01:30 occurs twice; pick the earlier (EDT, -4).
        // 01:30 EDT = 05:30 UTC.
        let local = try XCTUnwrap(ICalDateTime.parse("19981101T013000"))
        XCTAssertEqual(zone.utc(fromLocal: local), epoch(1998, 11, 1, 5, 30))
    }

    func testBerlinTransitions() throws {
        let cal = calendar(berlin)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("Europe/Berlin", in: cal))
        // 1998-03-29 00:00 UTC is the spring-forward instant (CET +1 -> CEST +2).
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 3, 28, 23, 59)), 1 * 3600)
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 3, 29, 0, 0)), 2 * 3600)
        // 1998-10-25 00:00 UTC is the fall-back instant (CEST +2 -> CET +1).
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 10, 24, 23, 59)), 2 * 3600)
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 10, 25, 0, 0)), 1 * 3600)
    }

    func testSydneyTransitions() throws {
        let cal = calendar(sydney)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("Australia/Sydney", in: cal))
        // 1998-10-03 16:00 UTC is the spring-forward instant (AEST +10 -> AEDT +11).
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 10, 3, 15, 59)), 10 * 3600)
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 10, 3, 16, 0)), 11 * 3600)
        // 1999-04-03 16:00 UTC is the fall-back instant (AEDT +11 -> AEST +10).
        XCTAssertEqual(zone.offset(atUTC: epoch(1999, 4, 3, 15, 59)), 11 * 3600)
        XCTAssertEqual(zone.offset(atUTC: epoch(1999, 4, 3, 16, 0)), 10 * 3600)
    }

    func testFoundationFallback() throws {
        let cal = calendar("")
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("America/New_York", in: cal))
        // 1998-07-15 EDT = -4.
        XCTAssertEqual(zone.offset(atUTC: epoch(1998, 7, 15, 12)), -4 * 3600)
    }

    func testUnknownTzidNil() throws {
        let cal = calendar("")
        XCTAssertNil(TimeZoneResolver.resolve("Not/AZone", in: cal))
    }
}
