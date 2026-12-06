# swift-icalendar

An iCalendar (RFC 5545) parser and serializer for Swift, with full
recurrence-rule (RRULE) expansion and time-zone handling. Requires Swift 5.10
or later; works on macOS, iOS and Linux. No dependencies.

Untrusted input is safe to parse: malformed or hostile calendars throw
errors rather than crash (nesting is limited to 256 levels by default, see
`Calendar.parse(_:maxDepth:strict:)`). Parsing is lenient by default;
pass `strict: true` to reject stray lines, trailing content and truncated
input.

## Quick start

```swift
import ICALendar

let cal = try Calendar.parse(icsText)
let text = cal.serialized            // canonical form, ready to send

// Expand a recurring event:
let set = RecurrenceSet(
    dtstart: ICalDateTime.parse("20260115T090000Z")!,
    rule: Recur.parse("FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=10")!
)
for occ in set.occurrences { print(occ) }
```

See [docs/API.md](docs/API.md) for the full API guide with examples.

## Status

Released: **v0.1.0**. See [CHANGELOG.md](CHANGELOG.md),
[ROADMAP.md](ROADMAP.md) and [STATUS.md](STATUS.md).

## License

MIT.
