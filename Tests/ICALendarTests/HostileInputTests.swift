import XCTest
@testable import ICALendar

/// Regression tests for inputs that used to trap, hang or be accepted
/// silently. Inputs stay small so the tests are fast in debug builds.
final class HostileInputTests: XCTestCase {

    // MARK: Non-ASCII digits

    func testTimeParserRejectsNonASCIIDigits() {
        XCTAssertNil(ICalTime.parse("½½½½½½"))
        XCTAssertNil(ICalTime.parse("٠١٢٣٤٥"))
        XCTAssertNil(ICalTime.parse("①②③④⑤⑥"))
        XCTAssertEqual(ICalTime.parse("123456"), ICalTime(hour: 12, minute: 34, second: 56))
    }

    func testOffsetParserRejectsNonASCIIDigits() {
        XCTAssertNil(ICalUTCOffset.parse("+½½½½"))
        XCTAssertNil(ICalUTCOffset.parse("-٠١٠٠"))
        XCTAssertEqual(ICalUTCOffset.parse("+0530")?.seconds, 19800)
    }

    func testDateAndDurationRejectNonASCIIDigits() {
        XCTAssertNil(ICalDate.parse("٢٠٢٠٠١٠١"))
        XCTAssertNil(ICalDuration.parse("P①D"))
        XCTAssertNil(ICalDuration.parse("PT٣H"))
    }

    func testByDayRejectsNonASCIIAndOutOfRangeOrdinals() {
        XCTAssertNil(Recur.parseByDay("٣MO"))
        XCTAssertNil(Recur.parseByDay("99999999999MO"))
        XCTAssertNil(Recur.parseByDay("99999999999999999999MO"))
        XCTAssertNil(Recur.parseByDay("54MO"))
        XCTAssertNil(Recur.parseByDay("0MO"))
        XCTAssertEqual(Recur.parseByDay("-53FR")?.ordinal, -53)
    }

    func testHugeByDayOrdinalDoesNotTrapExpansion() {
        let rule = Recur.parse("FREQ=MONTHLY;COUNT=3;BYDAY=99999999999MO")!
        let start = ICalDateTime.parse("20240101T090000")!
        _ = Array(RecurrenceEngine(rule: rule, dtstart: start).occurrences.prefix(5))
    }

    func testVTimezoneWithNonASCIIByDayDoesNotTrap() throws {
        let ics = Self.timezone(dtstart: "19700101T000000",
                                rrule: "FREQ=YEARLY;BYMONTH=3;BYDAY=٣MO")
        let cal = try ICalCalendar.parse(ics)
        _ = TimeZoneResolver.resolve("X", in: cal)
    }

    // MARK: VTIMEZONE

    func testVTimezoneStartingAfter2100DoesNotTrap() throws {
        let cal = try ICalCalendar.parse(Self.timezone(dtstart: "22000101T000000", rrule: nil))
        _ = TimeZoneResolver.resolve("X", in: cal)
    }

    static func timezone(dtstart: String, rrule: String?) -> String {
        var s = "BEGIN:VCALENDAR\r\nBEGIN:VTIMEZONE\r\nTZID:X\r\nBEGIN:STANDARD\r\n"
        s += "DTSTART:\(dtstart)\r\nTZOFFSETFROM:+0000\r\nTZOFFSETTO:+0100\r\n"
        if let r = rrule { s += "RRULE:\(r)\r\n" }
        s += "END:STANDARD\r\nEND:VTIMEZONE\r\nEND:VCALENDAR\r\n"
        return s
    }

    // MARK: Component parsing

    func testDeepNestingThrows() {
        let n = ComponentParser.defaultMaxDepth + 5
        let text = String(repeating: "BEGIN:X\r\n", count: n)
            + String(repeating: "END:X\r\n", count: n)
        XCTAssertThrowsError(try ICalCalendar.parse(text)) {
            XCTAssertEqual($0 as? ComponentError,
                           .nestingTooDeep(limit: ComponentParser.defaultMaxDepth))
        }
    }

    func testVeryDeepUnterminatedNestingThrowsWithoutCrashing() {
        let text = String(repeating: "BEGIN:X\r\n", count: 20_000)
        XCTAssertThrowsError(try ICalCalendar.parse(text))
    }

    func testDepthLimitIsConfigurable() throws {
        let text = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        XCTAssertThrowsError(try ICalCalendar.parse(text, maxDepth: 1))
        XCTAssertNoThrow(try ICalCalendar.parse(text, maxDepth: 2))
    }

    func testMissingEndThrowsUnexpectedEndInStrictMode() throws {
        let text = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:x\r\n"
        XCTAssertThrowsError(try ICalCalendar.parse(text, strict: true)) {
            XCTAssertEqual($0 as? ComponentError, .unexpectedEnd)
        }
        XCTAssertThrowsError(try ICalCalendar.parse("BEGIN:VCALENDAR\r\nEND:VEVENT\r\n", strict: true))
        // Lenient (default) parsing closes open components at the end.
        let cal = try ICalCalendar.parse(text)
        XCTAssertEqual(cal.root.subcomponents.first?.name, "VEVENT")
        XCTAssertEqual(cal.root.subcomponents.first?.properties.first?.value, "x")
        XCTAssertThrowsError(try ICalCalendar.parse("BEGIN:VCALENDAR\r\nEND:VEVENT\r\n"))
    }

    func testTrailingContentThrowsInStrictMode() throws {
        let one = "BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n"
        XCTAssertNoThrow(try ICalCalendar.parse(one + "\r\n\r\n", strict: true))
        XCTAssertThrowsError(try ICalCalendar.parse(one + one, strict: true)) {
            XCTAssertEqual($0 as? ComponentError, .trailingContent)
        }
        XCTAssertThrowsError(try ICalCalendar.parse(one + "JUNK:1\r\n", strict: true))
        XCTAssertEqual(try ICalCalendar.parse(one + one), try ICalCalendar.parse(one))
        XCTAssertEqual(try ICalCalendar.parse(one + "JUNK:1\r\n"), try ICalCalendar.parse(one))
    }

    func testLineWithoutColonThrowsInStrictMode() throws {
        let text = "BEGIN:VCALENDAR\r\nNOCOLON\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n"
        XCTAssertThrowsError(try ICalCalendar.parse(text, strict: true)) {
            XCTAssertEqual($0 as? ComponentError, .malformedLine("NOCOLON"))
        }
        let cal = try ICalCalendar.parse(text)
        XCTAssertEqual(cal.root.properties.map(\.name), ["VERSION"])
    }

    func testEmptyComponentNameThrows() {
        XCTAssertThrowsError(try ComponentParser.parse(["BEGIN:", "END:"])) {
            XCTAssertEqual($0 as? ComponentError, .malformedLine("BEGIN:"))
        }
        let nested = ["BEGIN:VCALENDAR", "BEGIN:", "END:", "END:VCALENDAR"]
        XCTAssertThrowsError(try ComponentParser.parse(nested)) {
            XCTAssertEqual($0 as? ComponentError, .malformedLine("BEGIN:"))
        }
    }

    func testKeywordsAndNamesAreCaseInsensitive() throws {
        let text = "begin:vcalendar\r\nversion:2.0\r\nbegin:vevent\r\nsummary:x\r\nend:vevent\r\nend:vcalendar\r\n"
        let cal = try ICalCalendar.parse(text)
        XCTAssertEqual(cal.root.name, "VCALENDAR")
        XCTAssertEqual(cal.root.property("VERSION")?.value, "2.0")
        XCTAssertEqual(cal.root.component("VEVENT")?.property("SUMMARY")?.value, "x")
    }
}

/// Compile-time check that the public value types can cross concurrency
/// domains.
final class SendableConformanceTests: XCTestCase {
    func testPublicValueTypesAreSendable() {
        func requireSendable<T: Sendable>(_: T.Type) {}
        requireSendable(ICalCalendar.self)
        requireSendable(ICalComponent.self)
        requireSendable(ICalProperty.self)
        requireSendable(Recur.self)
        requireSendable(ICalDateTime.self)
        requireSendable(ICalDuration.self)
        requireSendable(Occurrence.self)
        requireSendable(RecurrenceEngine.self)
        requireSendable(ResolvedZone.self)
        requireSendable(ComponentError.self)
    }
}
