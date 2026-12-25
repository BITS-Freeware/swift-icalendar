# swift-icalendar

An iCalendar (RFC 5545) parser and serializer for Swift, with full
recurrence-rule (RRULE) expansion and time-zone handling. Requires Swift 5.10
or later; works on macOS, iOS, and Linux. No dependencies.

Untrusted input is safe to parse: malformed or hostile calendars throw
errors rather than crash (nesting is limited to 256 levels by default, see
`ICalCalendar.parse(_:maxDepth:strict:)`). Parsing is lenient by default;
pass `strict: true` to reject stray lines, trailing content, and truncated
input.

The recurrence engine is checked against the 35 examples in RFC 5545 and 217
cases from python-dateutil, and the time zones against the system's.

## Quick start

```swift
import ICALendar

let cal = try ICalCalendar.parse(icsText)
let text = cal.serialized            // canonical form, ready to send

// When does each event take place? Rules, exceptions, moved and cancelled
// occurrences, and time zones are all taken into account.
for event in cal.recurringComponents() {
    for occurrence in event.recurrence.occurrences.prefix(10) {
        print(occurrence, event.component(for: occurrence).property("SUMMARY")?.text ?? "")
    }
}

// Write an event:
let new = CalendarBuilder().version("2.0").prodID("-//Example//EN").event(
    ComponentBuilder("VEVENT").uid("alice-1@example.com").dtstamp("20260101T120000Z")
        .dtstart(ICalDate(year: 2026, month: 1, day: 15)).summary("Day off")
        .rrule(Recur(freq: .yearly))
)

// What does RFC 5545 say about it?
for issue in CalendarValidator.validate(new.calendar) { print(issue.path, issue.message) }
```

## Add it to a package

```swift
.package(url: "https://github.com/BITS-Freeware/swift-icalendar.git", from: "0.2.0")
```

The product and the module are called `ICALendar`.

See [docs/API.md](docs/API.md) for the full API guide with examples.

## Web Pages

- [swift-icalendar on bristleconeit.com](https://bristleconeit.com/freeware/swift-icalendar/): what it does, how to install it, and the release notes

## Status

Released: **v0.2.0**. See [CHANGELOG.md](CHANGELOG.md),
[ROADMAP.md](ROADMAP.md), and [STATUS.md](STATUS.md).

## License

[MIT](LICENSE). The test vectors from python-dateutil have [their own
license](Tests/Vectors/NOTICE).
