# Log (archive)

Older STATUS.md log lines, moved here to keep STATUS.md short.

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. M1 done (content lines, property, TEXT escape), CI green.
- 2026-12-01: M2 done (value types), 72 tests, CI green.
- 2026-12-01: M3 done (components + calendar parse/serialize), 80 tests, CI green.
- 2026-12-01: M4 done (time zones: VTIMEZONE resolution + DST gap/overlap; 3 zones both directions). Fixed negative BYDAY parsing. 90 tests, CI green. Starting M5.
- 2026-12-01: M5 engine: 35 RFC examples pass, 163 tests green (7fcdbad). Next: split engine file, RDATE/EXDATE/RECURRENCE-ID, vendor vectors.
- 2026-12-01: Split RecurrenceEngine.swift (625 lines) into 4 files <400 lines each (d30879c). 163 tests green. Next: RDATE/EXDATE/RECURRENCE-ID as RecurrenceSet, vendor vectors.
- 2026-12-01: M5 RecurrenceSet: RDATE/EXDATE/RECURRENCE-ID layered on the engine (decision 0031), lazy sequence + range query. 173 tests green (a94b89a). Next: vendor recurrence vectors, record counts.
- 2026-12-02: M5 sub-daily engine rewritten to a wall-clock algorithm; 87/87 sub-daily vectors pass. Periodic fixes: BYWEEKNO last-week-of-last-year (wnomask), nmdaymask off-by-one (negative BYMONTHDAY), DST-gap skip (RFC 5545 3.8.5.3). 180 tests green; all 214 RRULE + 3 SET vectors pass.
- 2026-12-02: Pushed a947c92 (sub-daily wall-clock engine + periodic fixes + 214 RRULE / 3 SET vendored vectors). check.sh green locally. CI green on a947c92 + 371b478.
- 2026-12-03: M6 writer + validation: CalendarBuilder (fluent, reference-type) + CalendarValidator (table-driven RFC 5545 rules + cross-rules), 29 validator + 11 builder tests. 216 tests, 0 failures. check.sh green locally.
- 2026-12-03: M7 interop corpus: 24 real-world-shaped .ics files (Google/Apple/Outlook + hand-written edge cases, fake data) under Tests/Interop + InteropCorpusTests (parse + round-trip each). 222 tests, 0 failures. check.sh green locally.
- 2026-12-03: M8 docs: docs/API.md API guide, CHANGELOG.md [0.1.0], README quick start, DocExampleTests (5) proving the documented API. 227 tests, 0 failures. check.sh green locally.
- 2026-12-03: moved to BITS-Freeware/swift-icalendar.
- 2026-12-04: Audit fixes: ASCII-only digit parsing, nesting limit, END/trailing/malformed-line errors, INTERVAL clamp, Recur.validate, gaveUp flag, Sendable, 5.10 CI job, vendored-data NOTICE. check.sh green.

## M6 writer + validation: state (2026-12-03)
- CalendarBuilder: typed fluent builder (reference-type classes) for
  VCALENDAR/VEVENT/VTODO/VTIMEZONE/VALARM/VJOURNAL/VFREEBUSY; `.calendar` /
  `.serialized` accessors. 11 builder tests.
- CalendarValidator: table-driven RFC 5545 required-property + count rules
  (MUST=error, SHOULD=warning) + cross-rules (DTEND/DURATION, DUE/DURATION,
  VALARM DISPLAY/AUDIO/EMAIL SUMMARY, VTIMEZONE STANDARD/DAYLIGHT). 29 tests,
  one per rule.
- Full suite: 216 tests, 0 failures. check.sh green locally.

## M5 sub-daily + periodic engine: state (2026-12-02)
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
  SET 3: all conformance vectors green.

## M8 docs + v0.1.0: current state (2026-12-03)
- docs/API.md: full API guide (install, parse/serialize, component tree,
  value types, builder, recurrence expansion, validation, errors, testing).
- CHANGELOG.md: [0.1.0] entry.
- README.md: quick start + links to API guide / CHANGELOG / ROADMAP / STATUS.
- DocExampleTests: 5 tests mirroring the API.md examples (round-trip,
  component-tree access, builder -> parse, recurrence expansion, validator)
  so the documented API is proven to compile and behave as written.
- 227 tests, 0 failures. check.sh green locally.
- DONE: committed d412426, pushed; tag v0.1.0 pushed; CI green on main
  (47061365834) and on the tag (47062227293). "Move to BITS-Freeware" listed
  under Needs the Maintainer. All milestones complete.

## M7 interop corpus: current state (2026-12-03)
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
