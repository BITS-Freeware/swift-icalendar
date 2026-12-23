# swift-icalendar API guide

A dependency-free iCalendar (RFC 5545) parser and serializer for Swift, with
full recurrence-rule (RRULE) expansion and time-zone handling. Works on
macOS, iOS, and Linux.

## Installation

Add the package to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-icalendar.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyTarget", dependencies: [
        .product(name: "ICALendar", package: "swift-icalendar"),
    ]),
]
```

Import it:

```swift
import ICALendar
```

## Parsing and serializing

`ICalCalendar.parse` takes the text of an iCalendar document and returns a
`ICalCalendar`. `serialized` produces the canonical text form (unfolding,
folding at 75 octets, and TEXT escaping are all handled for you).

```swift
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

let cal = try ICalCalendar.parse(text)
let out = cal.serialized
```

`ICalCalendar` is `Equatable`, so round-tripping is a one-liner:

```swift
let again = try ICalCalendar.parse(cal.serialized)
assert(cal == again)
```

To read a file, give `parse(utf8:)` its bytes. Some producers fold a long line
in the middle of a character, and decoding the file first would damage it:

```swift
let cal = try ICalCalendar.parse(utf8: Data(contentsOf: file))
```

The type is called `ICalCalendar`, like Foundation's. In a file that imports both,
write `ICALendar.Calendar`.

## The component tree

A `ICalCalendar` wraps a `root` `ICalComponent` (the `VCALENDAR`). Each `ICalComponent`
has a `name`, a flat `items` list, and two convenience views:

- `properties` : the property items in order.
- `subcomponents` : the nested components in order.

```swift
for event in cal.root.subcomponents where event.name == "VEVENT" {
    let summary = event.property("SUMMARY")?.value
    let dtstart = event.property("DTSTART")?.value
    print(summary, dtstart)
}
```

`property(_:)`, `properties(_:)`, `component(_:)`, and `components(_:)` find
items by name, in any case.

A `ICalProperty` has a `name`, a `value`, and `parameters`, each with a name and a
list of values. The `value` is the text as it is in the calendar. These read it:

| Accessor | For |
| --- | --- |
| `text` | a TEXT without its escapes, such as `SUMMARY` |
| `textList` | a list of TEXT, such as `CATEGORIES` |
| `textComponents` | a structured value, such as `GEO` |
| `date`, `dateTime`, `duration`, `recur` | one value of that type |
| `starts` | the dates of `RDATE` or `EXDATE` |
| `parameterValue(_:)`, `tzid` | a parameter |

The quotes of a parameter value, and the escapes of RFC 6868 for a quote, a
line break, and a `^`, are handled for you.

## Value types

The library models the RFC 5545 value types as plain Swift types:

- `ICalDate`: a calendar date (`YYYYMMDD`).
- `ICalTime`: a time of day, with 60 as a leap second.
- `ICalDateTime`: a date-time (`YYYYMMDDTHHMMSS`), with a `kind` of `.floating`
  or `.utc`.
- `ICalDuration`: a duration (`P15DT5H0M20S` or `P7W`).
- `ICalPeriod`: a start with an end or a duration.
- `ICalUTCOffset`: an offset (`+0100`).
- `ICalValue`: `Boolean`, `Integer`, `Float`, `Text`, `URI`, `Binary`, and
  `CalAddress`.
- `Recur`: a recurrence rule. Make one from typed parts, or from `Recur.Part`
  values for a part this library doesn't know:

```swift
// The last Friday of every other month, ten times.
let rule = Recur(freq: .monthly, interval: 2, count: 10,
                 byDay: [.init(ordinal: -1, weekday: 5)])
```

All of these have `parse` and `description` and are `Equatable`. A weekday is 0
for Sunday to 6 for Saturday.

## Building a calendar

`CalendarBuilder` is a fluent, reference-type builder. Start from the
calendar, add subcomponents, and read back the `ICalCalendar` or its
`serialized` text.

```swift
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

let text = cal.serialized
```

An `ICalDate` makes an all-day event, with the `VALUE=DATE` that it needs. Lists
of dates go to `rdate(_:tzid:)` and `exdate(_:tzid:)`.

The same fluent style works for `VTODO`, `VJOURNAL`, `VTIMEZONE`, and
`VFREEBUSY` via `todo(_:)`, `journal(_:)`, `timezone(_:)`, and
`freeBusy(_:)`.

No text can add a line to the calendar or change its structure: line breaks,
separators, and control characters are escaped, replaced, or left out where
they can't be.

## Recurrence expansion

For a calendar that was read, `recurringComponents(_:)` does all the work. It
takes `RRULE`, `RDATE`, `EXDATE`, the time zones, and the events that change or
cancel one occurrence of another:

```swift
for event in cal.recurringComponents() {
    for occurrence in event.recurrence.occurrences(from: monday, through: sunday) {
        let details = event.component(for: occurrence)
        print(occurrence, details.property("SUMMARY")?.text ?? "")
    }
}
```

`recurringComponents("VTODO")` does the same for to-dos. A rule can be without an
end, so ask for a range or a `prefix`.

`RecurrenceSet` is the part below that. It layers `RDATE`, `EXDATE`, and
`RECURRENCE-ID` on top of the RRULE engine. Give it a `dtstart`, an optional `rule`, an optional resolved
time zone, and the extra/exception dates; it then yields occurrences.

```swift
let set = RecurrenceSet(
    dtstart: ICalDateTime.parse("20260115T090000Z")!,
    rule: Recur.parse("FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=10")!
)

// Lazy, chronological sequence of all occurrences:
for occ in set.occurrences {
    print(occ)
}

// Or a bounded range:
let week = set.occurrences(
    from: ICalDateTime.parse("20260115T000000Z")!,
    through: ICalDateTime.parse("20260121T000000Z")!
)
```

Each `Occurrence` carries a `local` `ICalDateTime` and, when DTSTART is in UTC or
a time zone was supplied, the instant in `utc`.

## Time zones

`CalendarTimeZones(cal).zone("Europe/Berlin")` gives the zone that a TZID names:
the calendar's own `VTIMEZONE`, or else the system's zone of that name. Every
kind of onset is supported: DTSTART, RDATE, and any RRULE. A `ResolvedZone` can
also be made from a Foundation `TimeZone`.

A local time that occurs twice is the first of the two. One that doesn't exist,
because the clock was moved forward, is taken with the offset from before the
change (RFC 5545 section 3.3.5). An occurrence of a rule at such a time is left
out and doesn't count toward COUNT (section 3.3.10).

## Validation

`CalendarValidator.validate` returns a list of `ICalValidationIssue`s (path,
optional property, message, and a `severity`). It checks which properties a
component has and how often, the type and range of their values, and rules
between them: an end after the start, an UNTIL of the right type, a VTIMEZONE for
each TZID, and more.

```swift
let issues = CalendarValidator.validate(cal)
for issue in issues where issue.severity == .error {
    print(issue.path, issue.message)
}
```

## Error handling

`ICalCalendar.parse` throws on malformed input, such as an unbalanced
`BEGIN`/`END`. Value-type `parse` functions return `nil` instead of throwing, so you can
use optional binding for partial input.

`ICalCalendar.parse` throws `ComponentError`: `.missingBegin`, `.mismatchedEnd`
for an unbalanced `END`, `.malformedLine` for a `BEGIN:` with no name, and
`.nestingTooDeep` past `maxDepth` (default 256). By default it is lenient,
as in 0.1.0: lines without a colon are skipped, anything after the
`VCALENDAR` is ignored and a truncated calendar is closed at the end of the
input. `ICalCalendar.parse(text, strict: true)` throws for those instead:
`.unexpectedEnd` for truncated input, `.trailingContent` when anything
follows the `VCALENDAR` (for example a second one), and `.malformedLine` for
a line without a colon or a valid name, or with a control character. `BEGIN`/`END` and
property names are case-insensitive and normalized to upper case.

Recurrence rules: `Recur.parse` checks syntax only. Call `Recur.validate()`
to reject values that are out of range, parts that RFC 5545 doesn't allow
together, and rules that can never match (it throws `RecurError`). The engine
never traps: it treats a non-positive `INTERVAL` as 1, stops after year 9999, and
yields nothing for a rule with an invalid part, one that asks for a calendar
other than the Gregorian (RFC 7529), or one that cannot match in a full 400-year
cycle. When a very
sparse rule hits the internal iteration cap, `Occurrences.Iterator.gaveUp`
(and `SetOccurrences.Iterator.gaveUp`) is true, which tells "gave up" apart
from "no more occurrences".

## Testing

The package ships with a vendored set of RFC 5545 recurrence vectors and a
24-file interop corpus of real-world-shaped calendars (Google, Apple, and
Outlook exports plus hand-written edge cases) that must parse and
round-trip. Run the full suite with `swift test`.
