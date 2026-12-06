# swift-icalendar API guide

A dependency-free iCalendar (RFC 5545) parser and serializer for Swift, with
full recurrence-rule (RRULE) expansion and time-zone handling. Works on
macOS, iOS and Linux.

## Installation

Add the package to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-icalendar.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyTarget", dependencies: [
        .product(name: "ICALendar", package: "ICALendar"),
    ]),
]
```

Import it:

```swift
import ICALendar
```

## Parsing and serializing

`Calendar.parse` takes the text of an iCalendar document and returns a
`Calendar`. `serialized` produces the canonical text form (unfolding,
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

let cal = try Calendar.parse(text)
let out = cal.serialized
```

`Calendar` is `Equatable`, so round-tripping is a one-liner:

```swift
let again = try Calendar.parse(cal.serialized)
assert(cal == again)
```

## The component tree

A `Calendar` wraps a `root` `Component` (the `VCALENDAR`). Each `Component`
has a `name`, a flat `items` list, and two convenience views:

- `properties` — the property items in order.
- `subcomponents` — the nested components in order.

```swift
for event in cal.root.subcomponents where event.name == "VEVENT" {
    let summary = event.property("SUMMARY")?.value
    let dtstart = event.property("DTSTART")?.value
    print(summary, dtstart)
}
```

A `Property` has a `name`, a `value`, and `parameters` (an ordered
`[String: String]`).

## Value types

The library models the RFC 5545 value types as plain Swift types:

- `ICalDate` — a calendar date (`YYYYMMDD`).
- `ICalTime` — a time of day.
- `ICalDateTime` — a date-time (`YYYYMMDDTHHMMSS`), with a `kind` of
  `.floating` or `.utc`. `ICalDateTime.parse` reads the text form.
- `ICalDuration` — an RFC 5545 duration (`PnWnDTnHnMnS`).
- `Recur` — a recurrence rule. `Recur.Freq` is one of `secondly`,
  `minutely`, `hourly`, `daily`, `weekly`, `monthly`, `yearly`; the rest of
  the rule is a list of `Recur.Part(name:values:)`.

All of these have `parse`/`description` (or `serialize`) and are `Equatable`.

## Building a calendar

`CalendarBuilder` is a fluent, reference-type builder. Start from the
calendar, add subcomponents, and read back the `Calendar` or its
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

The same fluent style works for `VTODO`, `VJOURNAL`, `VTIMEZONE` and
`VFREEBUSY` via `todo(_:)`, `journal(_:)`, `timezone(_:)` and
`freeBusy(_:)`.

## Recurrence expansion

`RecurrenceSet` layers `RDATE`, `EXDATE` and `RECURRENCE-ID` on top of the
RRULE engine. Give it a `dtstart`, an optional `rule`, an optional resolved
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

Each `Occurrence` carries a `local` `ICalDateTime` and, when a time zone was
supplied, a `utc` `ICalDateTime?` (DST gaps and overlaps are resolved).

## Validation

`CalendarValidator.validate` returns a list of `ValidationIssue`s (path,
optional property, message, and a `severity`). An empty list means the
calendar satisfies the RFC 5545 property and cross-property rules the
library checks.

```swift
let issues = CalendarValidator.validate(cal)
for issue in issues where issue.severity == .error {
    print(issue.path, issue.message)
}
```

## Error handling

`Calendar.parse` throws on malformed input (bad line structure, an
unbalanced `BEGIN`/`END`, an unknown value type where one is required).
Value-type `parse` functions return `nil` instead of throwing, so you can
use optional binding for partial input.

`Calendar.parse` throws `ComponentError`: `.missingBegin`, `.mismatchedEnd`
for an unbalanced `END`, `.malformedLine` for a `BEGIN:` with no name, and
`.nestingTooDeep` past `maxDepth` (default 256). By default it is lenient,
as in 0.1.0: lines without a colon are skipped, anything after the
`VCALENDAR` is ignored and a truncated calendar is closed at the end of the
input. `Calendar.parse(text, strict: true)` throws for those instead:
`.unexpectedEnd` for truncated input, `.trailingContent` when anything
follows the `VCALENDAR` (for example a second one) and `.malformedLine` for
a line without a colon. `BEGIN`/`END` and
property names are case-insensitive and normalized to upper case.

Recurrence rules: `Recur.parse` checks syntax only. Call `Recur.validate()`
to reject out-of-range BY* values, a non-positive `INTERVAL` and rules that
can never match (it throws `RecurError`). The engine never traps: it treats
a non-positive `INTERVAL` as 1, stops after year 9999 and yields nothing for
an invalid rule or one that cannot match in a full 400-year cycle. When a very
sparse rule hits the internal iteration cap, `Occurrences.Iterator.gaveUp`
(and `SetOccurrences.Iterator.gaveUp`) is true, which tells "gave up" apart
from "no more occurrences".

## Testing

The package ships with a vendored set of RFC 5545 recurrence vectors and a
24-file interop corpus of real-world-shaped calendars (Google, Apple and
Outlook exports plus hand-written edge cases) that must parse and
round-trip. Run the full suite with `swift test`.
