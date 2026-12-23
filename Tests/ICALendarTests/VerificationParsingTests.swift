import XCTest
import Foundation
@testable import ICALendar

/// Parsing and VTIMEZONE checks added while verifying the hostile-input
/// hardening: real-world shapes still parse, every truncation throws, names
/// are normalized without touching values, and VTIMEZONE UNTIL is honored.
final class VerificationParsingTests: XCTestCase {

    /// A real-world-shaped calendar: VTIMEZONE, two VEVENTs, VALARMs, folded
    /// lines, lower-case x-names and parameters.
    static let realWorld = [
        "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Example Corp//Cal 1.0//EN",
        "BEGIN:VTIMEZONE", "TZID:Europe/Example",
        "BEGIN:DAYLIGHT", "TZOFFSETFROM:+0100", "TZOFFSETTO:+0200", "DTSTART:19810329T020000",
        "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU", "END:DAYLIGHT",
        "BEGIN:STANDARD", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100", "DTSTART:19961027T030000",
        "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU", "END:STANDARD", "END:VTIMEZONE",
        "BEGIN:VEVENT", "UID:one@example.com", "DTSTAMP:20240101T000000Z",
        "DTSTART;TZID=Europe/Example:20240105T090000", "RRULE:FREQ=WEEKLY;COUNT=4;BYDAY=FR",
        "SUMMARY:Weekly sync with a summary long enough that a producer folded i",
        " t across two lines", "x-custom-Prop;x-Param=MiXed:Keep This Case",
        "BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:Reminder", "TRIGGER:-PT15M", "END:VALARM",
        "END:VEVENT",
        "BEGIN:VEVENT", "UID:two@example.com", "DTSTAMP:20240101T000000Z",
        "DTSTART;VALUE=DATE:20240110", "SUMMARY:All day",
        "BEGIN:VALARM", "ACTION:AUDIO", "TRIGGER;RELATED=END:PT0M", "END:VALARM",
        "END:VEVENT", "END:VCALENDAR",
    ]

    func testRealWorldCalendarParsesAndRoundTrips() throws {
        let text = Self.realWorld.joined(separator: "\r\n") + "\r\n"
        let cal = try ICalCalendar.parse(text)
        XCTAssertEqual(cal.root.subcomponents.map { $0.name }, ["VTIMEZONE", "VEVENT", "VEVENT"])
        let event = cal.root.subcomponents[1]
        XCTAssertEqual(event.property("SUMMARY")?.value,
                       "Weekly sync with a summary long enough that a producer folded it across two lines")
        XCTAssertEqual(event.subcomponents.map { $0.name }, ["VALARM"])
        let reparsed = try ICalCalendar.parse(cal.serialized)
        XCTAssertEqual(reparsed, cal)
        XCTAssertEqual(reparsed.serialized, cal.serialized)
    }

    /// Every truncation at a line boundary loses at least one END, so strict
    /// parsing must throw instead of parsing it as a smaller calendar.
    func testEveryTruncationThrowsInStrictMode() {
        let lines = Self.realWorld
        for n in 0..<lines.count {
            let text = lines.prefix(n).joined(separator: "\r\n")
            XCTAssertThrowsError(try ICalCalendar.parse(text, strict: true), "prefix of \(n) lines")
            XCTAssertThrowsError(try ICalCalendar.parse(text + "\r\n", strict: true), "prefix of \(n) lines + CRLF")
        }
    }

    func testNamesAreUpperCasedButValuesAndParametersAreNot() throws {
        let text = "BEGIN:VCALENDAR\r\nx-wr-calname;x-Lang=en-GB:My Cal\r\nEND:VCALENDAR\r\n"
        let cal = try ICalCalendar.parse(text)
        let p = try XCTUnwrap(cal.root.property("X-WR-CALNAME"))
        XCTAssertEqual(p.value, "My Cal")
        XCTAssertEqual(p.parameters, [ICalProperty.Parameter(name: "x-Lang", values: ["en-GB"])])
        XCTAssertEqual(cal.serialized, "BEGIN:VCALENDAR\r\nX-WR-CALNAME;x-Lang=en-GB:My Cal\r\nEND:VCALENDAR\r\n")
        XCTAssertEqual(try ICalCalendar.parse(cal.serialized), cal)
    }

    /// A quoted parameter value may contain `;` (RFC 5545 3.1 quoted-string).
    func testQuotedParameterValueKeepsSemicolon() throws {
        let p = try XCTUnwrap(PropertyParser.parse("ATTENDEE;CN=\"Doe; Jane\";ROLE=CHAIR:mailto:jane@example.com"))
        XCTAssertEqual(p.parameters, [ICalProperty.Parameter(name: "CN", values: ["Doe; Jane"]),
                                      ICalProperty.Parameter(name: "ROLE", values: ["CHAIR"])])
        XCTAssertEqual(p.value, "mailto:jane@example.com")
        XCTAssertEqual(PropertyParser.parse(p.serialized), p)
    }

    /// Raw CR, LF and CRLF in text must all be escaped, so user text cannot
    /// start a new content line in the serialized calendar.
    func testTextWithCRLFCannotInjectALine() throws {
        XCTAssertEqual(TextEscape.escape("a\r\nb\rc\nd"), "a\\nb\\nc\\nd")
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("1@example.com").summary("x\r\nATTENDEE:mailto:mallory@example.com")
        cal.event(ev)
        let parsed = try ICalCalendar.parse(cal.serialized)
        let event = try XCTUnwrap(parsed.root.component("VEVENT"))
        XCTAssertNil(event.property("ATTENDEE"))
        XCTAssertEqual(event.property("SUMMARY").map { TextEscape.unescape($0.value) },
                       "x\nATTENDEE:mailto:mallory@example.com")
    }

    func testLeadingByteOrderMarkIsIgnored() throws {
        let cal = try ICalCalendar.parse("\u{FEFF}BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n")
        XCTAssertEqual(cal.root.property("VERSION")?.value, "2.0")
        XCTAssertThrowsError(try ICalCalendar.parse("\u{FEFF}\u{FEFF}BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n"))
    }

    // MARK: VTIMEZONE UNTIL

    private func offset(_ tz: String, _ tzid: String, at utc: String) throws -> Int {
        let cal = try ICalCalendar.parse(tz)
        let zone = try XCTUnwrap(TimeZoneResolver.resolve(tzid, in: cal))
        return zone.offset(atUTC: Date(timeIntervalSince1970: TimeInterval(ICalDateTime.parse(utc)!.wallSeconds)))
    }

    private func zone(_ tzid: String, _ subs: [[String]]) -> String {
        var lines = ["BEGIN:VCALENDAR", "BEGIN:VTIMEZONE", "TZID:\(tzid)"]
        for s in subs { lines += s }
        lines += ["END:VTIMEZONE", "END:VCALENDAR"]
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// East of UTC the last transition of a rule happens exactly at its UTC
    /// UNTIL, which is earlier on the wall clock than the local transition.
    func testUTCUntilIsComparedAsAnInstantEastOfUTC() throws {
        let tz = zone("Berlin", [
            ["BEGIN:DAYLIGHT", "TZOFFSETFROM:+0100", "TZOFFSETTO:+0200", "DTSTART:19810329T020000",
             "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU", "END:DAYLIGHT"],
            ["BEGIN:STANDARD", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100", "DTSTART:19800928T030000",
             "RRULE:FREQ=YEARLY;UNTIL=19950924T010000Z;BYMONTH=9;BYDAY=-1SU", "END:STANDARD"],
            ["BEGIN:STANDARD", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100", "DTSTART:19961027T030000",
             "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU", "END:STANDARD"],
        ])
        XCTAssertEqual(try offset(tz, "Berlin", at: "19941115T120000Z"), 3600)
        XCTAssertEqual(try offset(tz, "Berlin", at: "19950924T005959Z"), 7200)
        XCTAssertEqual(try offset(tz, "Berlin", at: "19950924T010000Z"), 3600)
        XCTAssertEqual(try offset(tz, "Berlin", at: "19951115T120000Z"), 3600)
        // From 1996 the September rule no longer applies.
        XCTAssertEqual(try offset(tz, "Berlin", at: "19961001T120000Z"), 7200)
        XCTAssertEqual(try offset(tz, "Berlin", at: "19961115T120000Z"), 3600)
    }

    /// The 2007 US change: old rules end with UNTIL, new rules begin with
    /// DTSTART.
    func testRuleChangeWithUntilAndDTSTARTWestOfUTC() throws {
        let tz = zone("NY", [
            ["BEGIN:DAYLIGHT", "TZOFFSETFROM:-0500", "TZOFFSETTO:-0400", "DTSTART:19870405T020000",
             "RRULE:FREQ=YEARLY;UNTIL=20060402T070000Z;BYMONTH=4;BYDAY=1SU", "END:DAYLIGHT"],
            ["BEGIN:STANDARD", "TZOFFSETFROM:-0400", "TZOFFSETTO:-0500", "DTSTART:19671029T020000",
             "RRULE:FREQ=YEARLY;UNTIL=20061029T060000Z;BYMONTH=10;BYDAY=-1SU", "END:STANDARD"],
            ["BEGIN:DAYLIGHT", "TZOFFSETFROM:-0500", "TZOFFSETTO:-0400", "DTSTART:20070311T020000",
             "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU", "END:DAYLIGHT"],
            ["BEGIN:STANDARD", "TZOFFSETFROM:-0400", "TZOFFSETTO:-0500", "DTSTART:20071104T020000",
             "RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU", "END:STANDARD"],
        ])
        XCTAssertEqual(try offset(tz, "NY", at: "20060320T120000Z"), -18000)
        XCTAssertEqual(try offset(tz, "NY", at: "20060402T070000Z"), -14400)
        XCTAssertEqual(try offset(tz, "NY", at: "20061030T120000Z"), -18000)
        XCTAssertEqual(try offset(tz, "NY", at: "20070320T120000Z"), -14400)
        XCTAssertEqual(try offset(tz, "NY", at: "20071030T120000Z"), -14400)
        XCTAssertEqual(try offset(tz, "NY", at: "20071105T120000Z"), -18000)
    }

    func testHostileVTimezoneRuleValuesDoNotTrap() throws {
        for rrule in ["FREQ=YEARLY;BYMONTH=9223372036854775807;BYDAY=1SU",
                      "FREQ=YEARLY;BYMONTH=-9223372036854775808", "FREQ=YEARLY;BYMONTH=0;BYDAY=-1SU",
                      "FREQ=YEARLY;UNTIL=99991231T235959Z;BYMONTH=13"] {
            let tz = zone("X", [["BEGIN:STANDARD", "TZOFFSETFROM:+0000", "TZOFFSETTO:+0100",
                                 "DTSTART:00000101T000000", "RRULE:\(rrule)", "END:STANDARD"]])
            // The rule is invalid, so it never fires. DTSTART is an onset of
            // its own (RFC 5545 section 3.6.5).
            XCTAssertEqual(try offset(tz, "X", at: "20240101T000000Z"), 3600, rrule)
        }
    }
}
