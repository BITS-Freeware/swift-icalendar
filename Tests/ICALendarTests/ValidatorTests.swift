import XCTest
@testable import ICALendar

/// Tests for `CalendarValidator`, one per RFC 5545 rule.
final class ValidatorTests: XCTestCase {

    // MARK: - Helpers

    private func dt(_ t: String) -> ICalDateTime { ICalDateTime.parse(t)! }

    /// A minimal, fully-valid calendar: VCALENDAR + one VEVENT.
    private func validCalendar() -> ICALendar.Calendar {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
            .dtstart(dt("20261117T090000Z")).summary("Hello")
        cal.event(ev)
        return cal.calendar
    }

    private func hasIssue(_ cal: ICALendar.Calendar, _ prop: String,
                          _ sev: ValidationIssue.Severity) -> Bool {
        CalendarValidator.validate(cal).contains {
            $0.property == prop && $0.severity == sev
        }
    }

    // MARK: - Baseline

    func test_validCalendarHasNoIssues() {
        XCTAssertTrue(CalendarValidator.validate(validCalendar()).isEmpty,
                      "got: \(CalendarValidator.validate(validCalendar()))")
    }

    // MARK: - VCALENDAR

    func test_vcalendarMissingVersion() {
        var cal = CalendarBuilder()
        cal.prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "VERSION", .error))
    }

    func test_vcalendarMissingProdID() {
        var cal = CalendarBuilder()
        cal.version("2.0")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "PRODID", .error))
    }

    func test_vcalendarDuplicateVersion() {
        var cal = CalendarBuilder()
        cal.version("2.0").version("2.0")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "VERSION", .error))
    }

    // MARK: - VEVENT

    func test_veventMissingUID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "UID", .error))
    }

    func test_veventMissingDTSTAMP() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "DTSTAMP", .error))
    }

    func test_veventMissingDTSTART() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "DTSTART", .error))
    }

    /// RFC 5545 section 3.6.1 lists SUMMARY as optional.
    func test_veventMissingSummaryIsFine() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertEqual(CalendarValidator.validate(cal.calendar), [])
    }

    func test_veventDuplicateUID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").uid("a@example.com")
            .dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "UID", .error))
    }

    func test_veventBothDTENDAndDuration() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
            .dtstart(dt("20261117T090000Z"))
            .dtend(dt("20261117T100000Z"))
            .duration("DURATION", ICalDuration(hours: 1))
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "DTEND", .error)) // MUST NOT, section 3.6.1
    }

    func test_veventDTENDAloneIsFine() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
            .dtstart(dt("20261117T090000Z")).dtend(dt("20261117T100000Z"))
        cal.event(ev)
        XCTAssertFalse(hasIssue(cal.calendar, "DTEND", .error))
    }

    // MARK: - VTODO

    func test_vtodoMissingUID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var todo = ComponentBuilder("VTODO")
        todo.dtstamp(dt("20261116T120000Z"))
        cal.todo(todo)
        XCTAssertTrue(hasIssue(cal.calendar, "UID", .error))
    }

    func test_vtodoMissingDTSTAMP() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var todo = ComponentBuilder("VTODO")
        todo.uid("a@example.com")
        cal.todo(todo)
        XCTAssertTrue(hasIssue(cal.calendar, "DTSTAMP", .error))
    }

    func test_vtodoBothDUEAndDuration() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var todo = ComponentBuilder("VTODO")
        todo.uid("a@example.com").dtstamp(dt("20261116T120000Z"))
            .due(dt("20261120T170000Z")).duration("DURATION", ICalDuration(days: 1))
        cal.todo(todo)
        XCTAssertTrue(hasIssue(cal.calendar, "DUE", .error)) // MUST NOT, section 3.6.2
    }

    // MARK: - VJOURNAL

    func test_vjournalMissingUID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var j = ComponentBuilder("VJOURNAL")
        j.dtstamp(dt("20261116T120000Z"))
        cal.journal(j)
        XCTAssertTrue(hasIssue(cal.calendar, "UID", .error))
    }

    // MARK: - VTIMEZONE

    func test_vtimezoneMissingTZID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var tz = ComponentBuilder("VTIMEZONE")
        var std = ComponentBuilder("STANDARD")
        std.dtstart(dt("19701101T020000")).tzoffsetFrom("-0400").tzoffsetTo("-0500")
        tz.subcomponent(std)
        cal.timezone(tz)
        XCTAssertTrue(hasIssue(cal.calendar, "TZID", .error))
    }

    func test_vtimezoneNoStandardOrDaylight() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var tz = ComponentBuilder("VTIMEZONE")
        tz.tzid("America/New_York")
        cal.timezone(tz)
        XCTAssertTrue(hasIssue(cal.calendar, "STANDARD", .error))
    }

    func test_standardMissingDTSTART() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var tz = ComponentBuilder("VTIMEZONE")
        tz.tzid("America/New_York")
        var std = ComponentBuilder("STANDARD")
        std.tzoffsetFrom("-0400").tzoffsetTo("-0500")
        tz.subcomponent(std)
        cal.timezone(tz)
        XCTAssertTrue(hasIssue(cal.calendar, "DTSTART", .error))
    }

    func test_standardMissingTZOFFSETTO() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var tz = ComponentBuilder("VTIMEZONE")
        tz.tzid("America/New_York")
        var std = ComponentBuilder("STANDARD")
        std.dtstart(dt("19701101T020000")).tzoffsetFrom("-0400")
        tz.subcomponent(std)
        cal.timezone(tz)
        XCTAssertTrue(hasIssue(cal.calendar, "TZOFFSETTO", .error))
    }

    func test_standardMissingTZOFFSETFROM() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var tz = ComponentBuilder("VTIMEZONE")
        tz.tzid("America/New_York")
        var std = ComponentBuilder("STANDARD")
        std.dtstart(dt("19701101T020000")).tzoffsetTo("-0500")
        tz.subcomponent(std)
        cal.timezone(tz)
        XCTAssertTrue(hasIssue(cal.calendar, "TZOFFSETFROM", .error))
    }

    // MARK: - VALARM

    func test_valarmMissingACTION() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        var alarm = ComponentBuilder("VALARM")
        alarm.trigger("-PT15M")
        ev.subcomponent(alarm)
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "ACTION", .error))
    }

    func test_valarmMissingTRIGGER() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        var alarm = ComponentBuilder("VALARM")
        alarm.action("DISPLAY")
        ev.subcomponent(alarm)
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "TRIGGER", .error))
    }

    /// A DISPLAY alarm needs a DESCRIPTION (RFC 5545 section 3.6.6), not a
    /// SUMMARY.
    func test_valarmDisplayWithoutDescription() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z")).summary("Event")
        var alarm = ComponentBuilder("VALARM")
        alarm.action("DISPLAY").trigger("-PT15M")
        ev.subcomponent(alarm)
        cal.event(ev)
        XCTAssertTrue(hasIssue(cal.calendar, "DESCRIPTION", .error))
        XCTAssertFalse(hasIssue(cal.calendar, "SUMMARY", .warning))
    }

    func test_valarmDisplayWithDescriptionIsFine() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z")).summary("Event")
        var alarm = ComponentBuilder("VALARM")
        alarm.action("DISPLAY").trigger("-PT15M").description("Be there")
        ev.subcomponent(alarm)
        cal.event(ev)
        XCTAssertEqual(CalendarValidator.validate(cal.calendar), [])
    }

    // MARK: - VFREEBUSY

    func test_vfreebusyMissingUID() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var fb = ComponentBuilder("VFREEBUSY")
        fb.dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z")).dtend(dt("20261117T180000Z"))
        cal.freeBusy(fb)
        XCTAssertTrue(hasIssue(cal.calendar, "UID", .error))
    }

    /// DTSTART and DTEND are optional (RFC 5545 section 3.6.4).
    func test_vfreebusyWithoutDTSTARTIsFine() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var fb = ComponentBuilder("VFREEBUSY")
        fb.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtend(dt("20261117T180000Z"))
        cal.freeBusy(fb)
        XCTAssertEqual(CalendarValidator.validate(cal.calendar), [])
    }

    func test_vfreebusyWithoutDTENDIsFine() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var fb = ComponentBuilder("VFREEBUSY")
        fb.uid("a@example.com").dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.freeBusy(fb)
        XCTAssertEqual(CalendarValidator.validate(cal.calendar), [])
    }

    // MARK: - Paths

    func test_issuePathPointsAtComponent() {
        var cal = CalendarBuilder()
        cal.version("2.0").prodID("-//Example//EN")
        var ev = ComponentBuilder("VEVENT")
        ev.dtstamp(dt("20261116T120000Z")).dtstart(dt("20261117T090000Z"))
        cal.event(ev)
        let issue = CalendarValidator.validate(cal.calendar).first { $0.property == "UID" }
        XCTAssertEqual(issue?.path, "VCALENDAR/VEVENT[0]")
    }

    // MARK: - Multiple issues

    func test_multipleIssuesAllReported() {
        var cal = CalendarBuilder()
        // No VERSION, no PRODID.
        var ev = ComponentBuilder("VEVENT")
        // No UID, no DTSTAMP, no DTSTART.
        cal.event(ev)
        let all = CalendarValidator.validate(cal.calendar)
        let props = Set(all.compactMap { $0.property })
        XCTAssertTrue(props.isSuperset(of: ["VERSION", "PRODID", "UID", "DTSTAMP", "DTSTART"]),
                      "got: \(props)")
    }
}
