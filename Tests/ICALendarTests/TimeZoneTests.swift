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
        // Shifted forward by the gap: 02:30 EDT = 06:30 UTC.
        let local = try XCTUnwrap(ICalDateTime.parse("19980308T023000"))
        XCTAssertEqual(zone.utc(fromLocal: local), epoch(1998, 3, 8, 6, 30))
    }

    func testLocalToUTCOverlap() throws {
        let cal = calendar(usEastern)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve("US-Eastern", in: cal))
        // 1998-11-01 01:30 occurs twice; pick the earlier (EDT, -4).
        // 01:30 EDT = 05:30 UTC.
        let local = try XCTUnwrap(ICalDateTime.parse("19981101T013000"))
        XCTAssertEqual(zone.utc(fromLocal: local), epoch(1998, 11, 1, 5, 30))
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
