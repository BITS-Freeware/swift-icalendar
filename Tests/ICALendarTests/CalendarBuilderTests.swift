import XCTest
@testable import ICALendar

/// Tests for the fluent `CalendarBuilder` / `ComponentBuilder` API.
final class CalendarBuilderTests: XCTestCase {

    // MARK: - Helpers

    /// Unfolds a serialized document into its logical lines.
    private func lines(_ s: String) -> [String] {
        Unfold.unfold(s)
    }

    private func dt(_ t: String) -> ICalDateTime { ICalDateTime.parse(t)! }
    private func d(_ t: String) -> ICalDate { ICalDate.parse(t)! }

    // MARK: - Full calendar

    func test_buildsFullCalendar() {
        var cal = CalendarBuilder()
        cal.version("2.0")
            .prodID("-//Example//EN")
            .calScale("GREGORIAN")
            .method("PUBLISH")

        var tz = ComponentBuilder("VTIMEZONE")
        tz.tzid("America/New_York")
        var std = ComponentBuilder("STANDARD")
        std.dtstart(ICalDateTime(date: d("19701101"), time: ICalTime(hour: 2, minute: 0, second: 0), kind: .floating))
            .tzoffsetFrom("-0400").tzoffsetTo("-0500").tzname("EST")
        var day = ComponentBuilder("DAYLIGHT")
        day.dtstart(ICalDateTime(date: d("19700308"), time: ICalTime(hour: 2, minute: 0, second: 0), kind: .floating))
            .tzoffsetFrom("-0500").tzoffsetTo("-0400").tzname("EDT")
        tz.subcomponent(std).subcomponent(day)
        cal.timezone(tz)

        var ev = ComponentBuilder("VEVENT")
        ev.uid("1234@example.com")
            .dtstamp(dt("20261116T120000Z"))
            .dtstart(dt("20261117T090000"), tzid: "America/New_York")
            .dtend(dt("20261117T100000"), tzid: "America/New_York")
            .summary("Test Event")
            .location("Room 1")
            .rrule(Recur.parse("FREQ=WEEKLY;COUNT=3")!)
        cal.event(ev)

        var todo = ComponentBuilder("VTODO")
        todo.uid("todo1@example.com")
            .dtstamp(dt("20261116T120000Z"))
            .summary("Test Todo")
            .due(dt("20261120T170000Z"))
        cal.todo(todo)

        let text = cal.serialized
        let l = lines(text)
        XCTAssertEqual(l.first, "BEGIN:VCALENDAR")
        XCTAssertEqual(l.last, "END:VCALENDAR")
        XCTAssertTrue(l.contains("VERSION:2.0"))
        XCTAssertTrue(l.contains("PRODID:-//Example//EN"))
        XCTAssertTrue(l.contains("CALSCALE:GREGORIAN"))
        XCTAssertTrue(l.contains("METHOD:PUBLISH"))
        XCTAssertTrue(l.contains("TZID:America/New_York"))
        XCTAssertTrue(l.contains("TZOFFSETFROM:-0400"))
        XCTAssertTrue(l.contains("TZNAME:EST"))
        XCTAssertTrue(l.contains("UID:1234@example.com"))
        XCTAssertTrue(l.contains("DTSTAMP:20261116T120000Z"))
        XCTAssertTrue(l.contains("DTSTART;TZID=America/New_York:20261117T090000"))
        XCTAssertTrue(l.contains("SUMMARY:Test Event"))
        XCTAssertTrue(l.contains("RRULE:FREQ=WEEKLY;COUNT=3"))
        XCTAssertTrue(l.contains("UID:todo1@example.com"))
        XCTAssertTrue(l.contains("DUE:20261120T170000Z"))
        // Structure: exactly one of each top-level component.
        XCTAssertEqual(l.filter { $0 == "BEGIN:VEVENT" }.count, 1)
        XCTAssertEqual(l.filter { $0 == "BEGIN:VTODO" }.count, 1)
        XCTAssertEqual(l.filter { $0 == "BEGIN:VTIMEZONE" }.count, 1)
        XCTAssertEqual(l.filter { $0 == "BEGIN:STANDARD" }.count, 1)
        XCTAssertEqual(l.filter { $0 == "BEGIN:DAYLIGHT" }.count, 1)
    }

    // MARK: - Round trip

    func test_roundTripIsStable() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
            .dtstart(dt("20261117T090000Z")).summary("Hello, World")
        cal.event(ev)

        let once = cal.serialized
        let reparsed = try! ICalCalendar.parse(once)
        let twice = reparsed.serialized
        XCTAssertEqual(once, twice)
    }

    // MARK: - Typed helpers

    func test_textEscaping() {
        var ev = ComponentBuilder("VEVENT")
        ev.summary("Line1\\Line2, with comma")
        let l = lines(ev.component.serialized)
        // RFC 5545 3.3.11: backslash, comma, newline are escaped.
        XCTAssertTrue(l.contains("SUMMARY:Line1\\\\Line2\\, with comma"),
                      "got: \(l)")
    }

    func test_dateTimeWithTzid() {
        var ev = ComponentBuilder("VEVENT")
        ev.dtstart(dt("20261117T090000"), tzid: "America/Chicago")
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("DTSTART;TZID=America/Chicago:20261117T090000"), "got: \(l)")
    }

    func test_dateTimeWithoutTzid() {
        var ev = ComponentBuilder("VEVENT")
        ev.dtstart(dt("20261117T090000Z"))
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("DTSTART:20261117T090000Z"), "got: \(l)")
    }

    func test_duration() {
        var ev = ComponentBuilder("VEVENT")
        ev.duration("DURATION", ICalDuration(days: 1, hours: 2, minutes: 30))
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("DURATION:P1DT2H30M"), "got: \(l)")
    }

    func test_recur() {
        var ev = ComponentBuilder("VEVENT")
        ev.rrule(Recur.parse("FREQ=DAILY;BYDAY=MO,TU,WE")!)
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("RRULE:FREQ=DAILY;BYDAY=MO,TU,WE"), "got: \(l)")
    }

    func test_booleanAndInteger() {
        var ev = ComponentBuilder("VEVENT")
        ev.boolean("TRANSP", true)
        ev.priority(5)
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("TRANSP:TRUE"), "got: \(l)")
        XCTAssertTrue(l.contains("PRIORITY:5"), "got: \(l)")
    }

    func test_attendeeWithParams() {
        var ev = ComponentBuilder("VEVENT")
        ev.attendee("mailto:alice@example.com", role: "REQ-PARTICIPANT", partStat: "NEEDS-ACTION")
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("ATTENDEE;ROLE=REQ-PARTICIPANT;PARTSTAT=NEEDS-ACTION:mailto:alice@example.com"),
                      "got: \(l)")
    }

    func test_categories() {
        var ev = ComponentBuilder("VEVENT")
        ev.categories(["work", "urgent"])
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("CATEGORIES:work,urgent"), "got: \(l)")
    }

    func test_genericPropertyWithParameter() {
        var ev = ComponentBuilder("VEVENT")
        ev.property("ATTACH", parameter: ("FMTTYPE", "text/plain"), value: "data:text/plain,hi")
        let l = lines(ev.component.serialized)
        XCTAssertTrue(l.contains("ATTACH;FMTTYPE=text/plain:data:text/plain,hi"), "got: \(l)")
    }
}
