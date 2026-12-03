# Changelog

All notable changes to swift-icalendar are listed here. The format is based
on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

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
