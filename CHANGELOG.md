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

### Changed (behavior)
- `Calendar.parse` now throws for a missing `END` (`unexpectedEnd`), content
  after the calendar (`trailingContent`), a line with no colon
  (`malformedLine`) and nesting deeper than 256 (`nestingTooDeep`); these
  inputs were previously accepted silently or crashed.
- BYDAY ordinals outside 1...53 are invalid and the token is dropped.
- Rules with out-of-range BY* values (including `BYSETPOS=0`) produce no
  occurrences.

### Added
- `Calendar.parse(_:maxDepth:)`, `ComponentParser.parse(_:maxDepth:)`.
- `Recur.validate()` and `RecurError`.
- `Occurrences.Iterator.gaveUp`.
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
