# Status

- **Current milestone:** M8 (docs + v0.1.0 tag)
- **Last done (committed, green):** M7 interop corpus (this push). 24 real-world-shaped .ics files (Google/Apple/Outlook exports + hand-written edge cases, all fake data) under Tests/Interop, loaded by path; InteropCorpusTests parses each and round-trips (parse -> serialize -> re-parse -> equal). 222 tests, 0 failures.
- **Next step:** M8 — README/usage docs, CHANGELOG, tag v0.1.0.
- **Blocked on:** nothing.

## M7 interop corpus — current state (2026-12-03)
- 24 real-world-shaped .ics files under Tests/Interop (loaded by path via
  #file, no SwiftPM resources): Google (basic, weekly/monthly recurring,
  all-day, VTIMEZONE+VALARM), Apple (basic, VTODO, VJOURNAL), Outlook
  (basic, daily recurring, VFREEBUSY), and hand-written edge cases (folded
  long line, escaped text, multi-attendee, RECURRENCE-ID override, floating
  time, UTF-8, DURATION, RDATE/EXDATE, multi-event, categories, GEO/URL,
  complex RRULE, recurring VTODO). All data is fake (alice@example.com).
- InteropCorpusTests: asserts >=20 files; every file parses and round-trips
  (parse -> serialize -> re-parse -> equal); plus targeted checks for
  folding, escaping, multi-attendee, and RECURRENCE-ID. 6 tests.
- Full suite: 222 tests, 0 failures. check.sh green locally.

## M6 writer + validation — current state (2026-12-03)
- CalendarBuilder: typed fluent builder (reference-type classes) for
  VCALENDAR/VEVENT/VTODO/VTIMEZONE/VALARM/VJOURNAL/VFREEBUSY; `.calendar` /
  `.serialized` accessors. 11 builder tests.
- CalendarValidator: table-driven RFC 5545 required-property + count rules
  (MUST=error, SHOULD=warning) + cross-rules (DTEND/DURATION, DUE/DURATION,
  VALARM DISPLAY/AUDIO/EMAIL SUMMARY, VTIMEZONE STANDARD/DAYLIGHT). 29 tests,
  one per rule.
- Full suite: 216 tests, 0 failures. check.sh green locally.

## M5 sub-daily + periodic engine — current state (2026-12-02)
- Sub-daily engine rewritten to a wall-clock algorithm (y/m/d/h/mi/se) ported
  from a python-validated reference: per-day BY* filter (negatives handled),
  timeset per step (BYHOUR/BYMINUTE/BYSECOND + DTSTART defaults), BYSETPOS on
  the timeset, per-frequency clock advance. 87/87 sub-daily vectors pass.
- Periodic engine fixes (all verified against the 214 RRULE + 3 SET vectors):
  - BYWEEKNO "last week of last year" block now mirrors the reference's
    `if lnumweeks in rr._byweekno` check (wnomask).
  - `nmdaymask` off-by-one fixed: `d - dim` -> `d - dim - 1` (reference
    convention: last day = -1). Fixed negative BYMONTHDAY (Ex16/Ex18).
  - DST gap: nonexistent local times (RFC 5545 3.8.5.3) are now skipped and
    do not count toward COUNT, via `ResolvedZone.existsLocal` in the emit loop.
- Full suite: 180 tests, 0 failures. PERIODIC 127, SUBDAILY 87, RRULE 214,
  SET 3 — all conformance vectors green.

## Needs the Maintainer

- Nothing yet.

## Log

(Older entries archived in docs/LOG.md.)

- 2026-12-02: M5 sub-daily engine rewritten to a wall-clock algorithm; 87/87 sub-daily vectors pass. Periodic fixes: BYWEEKNO last-week-of-last-year (wnomask), nmdaymask off-by-one (negative BYMONTHDAY), DST-gap skip (RFC 5545 3.8.5.3). 180 tests green; all 214 RRULE + 3 SET vectors pass.
- 2026-12-02: Pushed a947c92 (sub-daily wall-clock engine + periodic fixes + 214 RRULE / 3 SET vendored vectors). check.sh green locally. CI green on a947c92 + 371b478.
- 2026-12-03: M6 writer + validation: CalendarBuilder (fluent, reference-type) + CalendarValidator (table-driven RFC 5545 rules + cross-rules), 29 validator + 11 builder tests. 216 tests, 0 failures. check.sh green locally.
- 2026-12-03: M7 interop corpus: 24 real-world-shaped .ics files (Google/Apple/Outlook + hand-written edge cases, fake data) under Tests/Interop + InteropCorpusTests (parse + round-trip each). 222 tests, 0 failures. check.sh green locally.
