import XCTest
import Foundation
@testable import ICALendar

/// Mirrors the examples in docs/API.md so the documented API is proven to
/// compile and behave as written.
final class DocExampleTests: XCTestCase {

    func testParseAndSerializeRoundTrip() {
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        PRODID:-//Example//EN
        BEGIN:VEVENT
        UID:alice-1@example.com
        DTSTAMP:20260101T120000Z
        DTSTART:20260115T090000Z
        SUMMARY:Team sync
        END:VEVENT
        END:VCALENDAR
        """
        let cal = try! ICalCalendar.parse(text)
        let again = try! ICalCalendar.parse(cal.serialized)
        XCTAssertEqual(cal, again)
    }

    func testComponentTreeAccess() {
        let text = """
        BEGIN:VCALENDAR
        VERSION:2.0
        BEGIN:VEVENT
        SUMMARY:Team sync
        DTSTART:20260115T090000Z
        END:VEVENT
        END:VCALENDAR
        """
        let cal = try! ICalCalendar.parse(text)
        var found: (String?, String?) = (nil, nil)
        for event in cal.root.subcomponents where event.name == "VEVENT" {
            found = (event.property("SUMMARY")?.value,
                     event.property("DTSTART")?.value)
        }
        XCTAssertEqual(found.0, "Team sync")
        XCTAssertEqual(found.1, "20260115T090000Z")
    }

    func testBuilderProducesParseableCalendar() {
        let cal = CalendarBuilder()
            .version("2.0")
            .prodID("-//Example//EN")
            .event(
                ComponentBuilder("VEVENT")
                    .uid("alice-1@example.com")
                    .dtstamp(ICalDateTime.parse("20260101T120000Z")!)
                    .dtstart(ICalDateTime.parse("20260115T090000Z")!)
                    .summary("Team sync")
            )
        let parsed = try! ICalCalendar.parse(cal.serialized)
        XCTAssertEqual(parsed.root.subcomponents.first?.name, "VEVENT")
        XCTAssertEqual(parsed.root.subcomponents.first?.property("SUMMARY")?.value,
                       "Team sync")
    }

    func testRecurrenceExpansion() {
        let set = RecurrenceSet(
            dtstart: ICalDateTime.parse("20260115T090000Z")!,
            rule: Recur.parse("FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=10")!
        )
        var count = 0
        for _ in set.occurrences { count += 1 }
        XCTAssertEqual(count, 10)
    }

    func testValidatorRuns() {
        let cal = CalendarBuilder()
            .version("2.0")
            .prodID("-//Example//EN")
            .event(
                ComponentBuilder("VEVENT")
                    .uid("alice-1@example.com")
                    .dtstamp(ICalDateTime.parse("20260101T120000Z")!)
                    .dtstart(ICalDateTime.parse("20260115T090000Z")!)
                    .summary("Team sync")
            )
        let issues = CalendarValidator.validate(cal.calendar)
        // A well-formed calendar should have no error-severity issues.
        XCTAssertFalse(issues.contains { $0.severity == .error })
    }

    func testRecurringComponentsOfACalendar() throws {
        let cal = try ICalCalendar.parse(utf8: Array("""
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:alice-1@example.com
        DTSTART:20260115T090000Z
        RRULE:FREQ=WEEKLY
        SUMMARY:Team\\, sync
        END:VEVENT
        END:VCALENDAR
        """.utf8))
        let monday = ICalDateTime.parse("20260119T000000")!, sunday = ICalDateTime.parse("20260125T235959")!
        var found: [String] = []
        for event in cal.recurringComponents() {
            for occurrence in event.recurrence.occurrences(from: monday, through: sunday) {
                let details = event.component(for: occurrence)
                found.append("\(occurrence) " + (details.property("SUMMARY")?.text ?? ""))
            }
        }
        XCTAssertEqual(found, ["20260122T090000Z Team, sync"])
    }

    func testTypedRuleAndAllDayEvent() {
        let rule = Recur(freq: .monthly, interval: 2, count: 10, byDay: [.init(ordinal: -1, weekday: 5)])
        XCTAssertEqual(rule.description, "FREQ=MONTHLY;INTERVAL=2;COUNT=10;BYDAY=-1FR")
        let new = CalendarBuilder().version("2.0").prodID("-//Example//EN").event(
            ComponentBuilder("VEVENT").uid("alice-1@example.com").dtstamp("20260101T120000Z")
                .dtstart(ICalDate(year: 2026, month: 1, day: 15)).summary("Day off")
                .rrule(Recur(freq: .yearly))
        )
        XCTAssertEqual(CalendarValidator.validate(new.calendar), [])
    }
}
