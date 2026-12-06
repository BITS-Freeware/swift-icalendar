# Changelog

All notable changes to swift-icalendar are listed here. The format is based
on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed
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
- `Calendar.parse` ignores a leading byte-order mark.
- `RecurrenceSet` occurrences report `gaveUp` as well.

### Changed (behavior)
- `Calendar.parse` throws for a `BEGIN:` with no component name
  (`malformedLine`) and nesting deeper than 256 (`nestingTooDeep`); these
  inputs were previously accepted silently or crashed. Parsing otherwise
  stays lenient by default, as in 0.1.0: lines with no colon are skipped,
  content after the calendar is ignored and a truncated calendar is closed
  at the end of the input. The new `strict: true` parameter on
  `Calendar.parse` and `ComponentParser.parse` throws for those instead
  (`malformedLine`, `trailingContent`, `unexpectedEnd`).
- BYDAY ordinals outside 1...53 are invalid: `Recur.byDay` drops the token
  and the rule expands to nothing.
- Lower-case component and property names are written back in upper case.
- New `ComponentError` cases break exhaustive `switch` statements over it.
- `ResolvedZone.offsetAt` is now a `@Sendable` closure.
- Rules with out-of-range BY* values (including `BYSETPOS=0`) produce no
  occurrences.

### Added
- `Calendar.parse(_:maxDepth:strict:)`, `ComponentParser.parse(_:maxDepth:strict:)`.
- `Recur.validate()` and `RecurError`.
- `Occurrences.Iterator.gaveUp` and `SetOccurrences.Iterator.gaveUp`.
- `Sendable` conformances on the public value types.
- CI job on the Swift 5.10 floor; NOTICE for the vendored dateutil vectors.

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
