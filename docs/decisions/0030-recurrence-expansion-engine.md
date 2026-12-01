# 0030 — Recurrence expansion: pure date-math engine

## Context

M5 requires full RRULE expansion (every FREQ, every BY* part, COUNT, UNTIL,
WKST, BYSETPOS) plus RDATE/EXDATE/RECURRENCE-ID, as a lazy sequence with a
range query. The acceptance bar is that every canonical example in
`docs/rfc5545-recurrence-examples.md` (35 examples, all America/New_York
wall-clock) and every vendored vector passes.

The examples are all DAILY-or-coarser and are expressed as local wall-clock
dates. The RFC 5545 §3.8.5.3 algorithm is deterministic and depends only on
Gregorian calendar math (day-of-week, day-of-year, ISO week, month length) —
not on any platform's `Calendar`/`TimeZone` database.

## Decision

Implement expansion as a **pure, deterministic date-math engine** in the
`ICALendar` module:

- A small `Gregorian` helper (day-of-week via the days-from-civil/Hinnant
  formula, day-of-year, ISO week number, month length, add-days, week-start)
  with **no Foundation `Calendar`**, so results are identical on macOS and
  Linux and across runs.
- The engine works in **local wall-clock** space (the DTSTART's wall clock).
  For a floating DTSTART that is the value as written; for a UTC DTSTART the
  engine converts to the zone's local wall clock first. This matches the
  examples, which are wall-clock.
- The RFC "limit vs expand" rule falls out of a single uniform strategy: for
  each FREQ period, generate the candidate set at the finest granularity any
  BY* part needs, then apply every BY* part as an AND filter. Sub-daily BY*
  parts (BYHOUR/BYMINUTE/BYSECOND) expand the base time set; same/longer-
  period parts (BYMONTH, BYWEEKNO, BYYEARDAY, BYMONTHDAY, BYDAY) limit the
  date set. BYSETPOS is applied last, per period, to the filtered set.
- Invalid calendar dates (e.g. Feb 30) are simply never generated, so they
  are ignored and never counted toward COUNT, per the RFC.
- Non-existent local times (DST gaps) are skipped only when a zone is
  supplied; floating expansion never hits them.

## Consequences

- Expansion is a separate, testable unit from RRULE parsing (per the
  `Recur` doc comment). `Recur` gains typed accessors (`interval`, `count`,
  `until`, `wkst`, `byMonth`, `byWeekNo`, `byYearDay`, `byMonthDay`, `byDay`,
  `byHour`, `byMinute`, `bySecond`, `bySetPos`) in `RecurAccessors.swift`.
- The public API is a `RecurrenceEngine` (rule + DTSTART + optional zone)
  exposing a lazy `Occurrences` sequence and a range query
  `occurrences(from:through:)`. RDATE/EXDATE/RECURRENCE-ID are layered on top
  in a `RecurrenceSet` (next step).
- Sub-daily FREQ (SECONDLY/MINUTELY/HOURLY) is implemented with a step-and-
  filter approach; no canonical example exercises it, so it is covered by
  targeted unit tests rather than RFC examples.
