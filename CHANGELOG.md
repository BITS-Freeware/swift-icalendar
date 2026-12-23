# Changelog

All notable changes to swift-icalendar are listed here. The format is based
on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.2.0] - 2026-12-23

### Added
- `ICalCalendar.recurringComponents(_:)`: every event, to-do, or journal entry with
  all of its occurrences, from its RRULE, RDATE, and EXDATE, the components that
  change or cancel one of them, and the time zones. `RecurrenceSet(_:zones:)`
  does the same for one component.
- `CalendarTimeZones`, which reads the time zones of a calendar once,
  `ResolvedZone(_:)` for a Foundation `TimeZone`, and `ResolvedZone.utc`.
- `ICalCalendar.parse(utf8:)` and `Unfold.unfold(utf8:)` for the bytes of a file. A
  line that was folded in the middle of a character is read correctly.
- `ICalProperty.text`, `textList`, `textComponents`, `date`, `dateTime`, `duration`,
  `recur`, `starts`, `tzid`, and `parameterValue(_:)`; `ICalComponent.properties(_:)`
  and `components(_:)`. Names are found in any case.
- `Recur(freq:interval:count:until:...)` with typed parts.
- `ComponentBuilder`: all-day `due` and `recurrenceID`, `rdate` and `exdate` with
  lists of dates, `freeBusy`, `relatedTo`, `textList`, and a `trigger` with a
  duration.
- `ICalPeriod` initializers, `ICalDuration.isStandard`, and `isValid` on dates and
  times.
- `ICalCalendar.parse(_:maxDepth:strict:)`, `ComponentParser.parse(_:maxDepth:strict:)`.
- `Recur.validate()` and `RecurError`.
- `Occurrences.Iterator.gaveUp` and `SetOccurrences.Iterator.gaveUp`.
- `Sendable` conformances on the public value types.
- CI job on the Swift 5.10 floor; NOTICE for the vendored dateutil vectors.

### Fixed
- UNTIL with a DATE, which every all-day event has, was ignored, and the rule had
  no end. So did a COUNT or an UNTIL that can't be read; such a rule has no
  occurrences now.
- In a zone east of Greenwich, a local time that occurs twice was the second of
  the two. RFC 5545 asks for the first. A time in the gap when clocks are moved
  forward was an hour early everywhere; it is taken with the offset from before
  the gap.
- `VTIMEZONE`: DTSTART is always an onset. RDATE is supported, and so is every
  form of RRULE (only the first BYMONTH and BYDAY of a yearly rule were). The rules
  hold after 2100, and the offset before the first onset is the right one.
- `ComponentBuilder` wrote all-day dates without `VALUE=DATE`, which other
  programs refuse or misread, didn't escape commas in `categories`, and wrote a
  TZID next to a time in UTC.
- `CalendarValidator` reported every VTIMEZONE as having no STANDARD or DAYLIGHT.
  It asked for a SUMMARY, for DTSTART and DTEND in a VFREEBUSY, and for a single
  CATEGORIES and COMMENT, which RFC 5545 doesn't. See decision 0033.
- `PT0S`, the trigger of an alarm at the start of an event, and other durations of
  zero were refused, and a zero duration was written as `P`. `PT1H5S` and `P1W2D`,
  which RFC 5545 doesn't have, are written as `PT1H0M5S` and `P9D`.
- `\N` is a newline, and a time can have a leap second.
- Quotes and line breaks in parameter values are escaped as RFC 6868 says. A line
  break in any name, parameter, or value from a caller could add lines to the
  calendar.
- A combining mark after a `:`, `;`, `,`, or `"` hid it.
- BYWEEKNO=53 selected days in January after some years with 52 weeks, and
  BYWEEKNO=1 left out the last days of December in weekly rules.
- A rule with every hour, minute, and second of a year took gigabytes of memory.
- A date that is in RDATE twice was two occurrences.
- Floats with an exponent were read, and written for large and small numbers. A
  period could begin with a duration. Base64 with a missing digit was read on
  Swift 5.10.
- Parsers no longer trap on non-ASCII "digits" (`ICalTime`, `ICalUTCOffset`,
  BYDAY in rules and VTIMEZONE); `ICalDate` and `ICalDuration` now reject them.
- A VTIMEZONE with a DTSTART after 2100 no longer traps.
- `INTERVAL` of 0, negative or huge values, and out-of-range BYDAY ordinals,
  no longer trap or stall the recurrence engine.
- Impossible rules (e.g. `BYMONTH=2;BYMONTHDAY=31`) return no occurrences
  immediately instead of after about a second of CPU.
- VTIMEZONE yearly rules respect DTSTART and UNTIL.
- Component names and property names are case-insensitive (normalized to
  upper case).
- Rules starting before 1970 got the wrong weekday for BYDAY and WEEKLY.
- Rules starting in year 0, a signed BY* value of `Int.min`, and a BYDAY
  ordinal larger than its month or year no longer trap; a rule starting in
  year 0 no longer repeats DTSTART.
- A large valid `INTERVAL` is honored exactly instead of being clamped, and
  expansion stops after year 9999.
- Rules that can never match (e.g. a weekday that never falls on a given
  date) end within one 400-year cycle instead of after the iteration cap.
- BYDAY accepts `+1MO` and rejects a sign with no ordinal (`-MO`).
- BYDAY mixing ordinal and plain weekdays (`BYDAY=1MO,TU`) matches both;
  sub-daily rules accept ordinal BYDAY, and keep their INTERVAL phase across
  days that BY* parts skip (matching python-dateutil).
- A VTIMEZONE UNTIL in UTC is compared as an instant (it was off by the
  offset east of UTC); a VTIMEZONE rule with out-of-range parts is ignored
  instead of trapping in Foundation on Swift 5.10. The transition table is
  about three times faster to build.
- A quoted parameter value may contain `;`.
- Text escaping turns CRLF into `\n`, so builder text cannot inject lines.
- `ICalCalendar.parse` ignores a leading byte-order mark.
- `RecurrenceSet` occurrences report `gaveUp` as well.

### Changed (names)
- **Four public types have new names**, because `Calendar` clashed with
  Foundation's: use `ICalCalendar`, `ICalComponent`, `ICalProperty`, and
  `ICalValidationIssue`. The old names still work, with a warning, except
  `Calendar`.

### Changed (behavior)
- An occurrence of a UTC DTSTART has its instant in `utc`, also without a zone.
- `Recur.validate()` also refuses parts that RFC 5545 doesn't allow together, and
  `RecurError` has the new cases `notAllowed` and `unsupported`. A rule for a
  calendar other than the Gregorian (RFC 7529) has no occurrences.
- `ComponentBuilder.uid`, `prodID`, and `tzid` take plain text and escape it.
- `ComponentBuilder.rdate(_:)` and `exdate(_:)` with a rule, `relatedType(_:)`, and
  `fbtype(_:)` are deprecated: iCalendar has no such properties.
- Control characters, which a calendar can't have, are left out when reading.
- Both DTEND and DURATION is an error for the validator, not a warning.
- `ICalCalendar.parse` throws for a `BEGIN:` with no component name
  (`malformedLine`) and nesting deeper than 256 (`nestingTooDeep`); these
  inputs were previously accepted silently or crashed. Parsing otherwise
  stays lenient by default, as in 0.1.0: lines with no colon are skipped,
  content after the calendar is ignored and a truncated calendar is closed
  at the end of the input. The new `strict: true` parameter on
  `ICalCalendar.parse` and `ComponentParser.parse` throws for those instead
  (`malformedLine`, `trailingContent`, `unexpectedEnd`).
- BYDAY ordinals outside 1...53 are invalid: `Recur.byDay` drops the token
  and the rule expands to nothing.
- Lower-case component and property names are written back in upper case.
- New `ComponentError` cases break exhaustive `switch` statements over it.
- `ResolvedZone.offsetAt` is now a `@Sendable` closure.
- Rules with out-of-range BY* values (including `BYSETPOS=0`) produce no
  occurrences.

### Performance
- Expanding a rule is 2 to 14 times faster: 100,000 daily occurrences take
  0.02 seconds, and 0.08 in a time zone.

## [0.1.0] - 2026-12-03

First tagged release.

### Added
- iCalendar (RFC 5545) parser and serializer: `Calendar.parse` /
  `Calendar.serialized`, with unfolding, folding at 75 octets, and TEXT
  escaping.
- Value types: `ICalDate`, `ICalTime`, `ICalDateTime` (floating/UTC),
  `ICalDuration`, and `Recur` (recurrence rules).
- Component model: `Component`, `Property`, and the `VCALENDAR`/`VEVENT`/
  `VTODO`/`VJOURNAL`/`VTIMEZONE`/`VFREEBUSY` tree.
- Time-zone handling: `VTIMEZONE` resolution with DST gap/overlap handling.
- Full RRULE expansion: all seven frequencies, sub-daily wall-clock engine,
  and `BYWEEKNO`/`BYMONTHDAY`/DST-gap edge cases.
- `RecurrenceSet`: `RDATE`, `EXDATE` and `RECURRENCE-ID` layered on the
  engine, with a lazy chronological sequence and a bounded range query.
- `CalendarBuilder` / `ComponentBuilder`: a fluent builder for constructing
  calendars.
- `CalendarValidator`: table-driven RFC 5545 property and cross-property
  rules, returning `ValidationIssue`s.
- Vendored RFC 5545 recurrence vectors (214 RRULE + 3 SET) and a 24-file
  interop corpus of real-world-shaped calendars that parse and round-trip.
