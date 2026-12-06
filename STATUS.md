# Status

- **Current milestone:** M8 (docs + v0.1.0 tag) — DONE. Tag v0.1.0 pushed, CI green on the tag (run 47062227293). All milestones complete.
- **Last done (committed, green):** M8 docs (d412426): docs/API.md API guide, CHANGELOG.md [0.1.0], README quick start, DocExampleTests (5) proving the documented API. 227 tests, 0 failures. Tag v0.1.0 pushed; CI green on main (47061365834) and on the tag (47062227293).
- **Next step:** none — swift-icalendar is done. Remaining item is listed under Needs the Maintainer.
- **Blocked on:** nothing.

## M8 docs + v0.1.0 — current state (2026-12-03)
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

## Needs the Maintainer

- Rename the public `Calendar` type (it collides with `Foundation.Calendar`); breaking API change.
- Decide on Swift 6 language mode; breaking change.
- Replace `Tests/Vectors/NOTICE` with the full python-dateutil license text and copyright holders.
- Full VTIMEZONE modelling (multiple BYMONTH, COUNT, RDATE-only rules) is still simplified; see docs/decisions/0032.

## Log

(Older entries archived in docs/LOG.md.)

- 2026-12-02: M5 sub-daily engine rewritten to a wall-clock algorithm; 87/87 sub-daily vectors pass. Periodic fixes: BYWEEKNO last-week-of-last-year (wnomask), nmdaymask off-by-one (negative BYMONTHDAY), DST-gap skip (RFC 5545 3.8.5.3). 180 tests green; all 214 RRULE + 3 SET vectors pass.
- 2026-12-02: Pushed a947c92 (sub-daily wall-clock engine + periodic fixes + 214 RRULE / 3 SET vendored vectors). check.sh green locally. CI green on a947c92 + 371b478.
- 2026-12-03: M6 writer + validation: CalendarBuilder (fluent, reference-type) + CalendarValidator (table-driven RFC 5545 rules + cross-rules), 29 validator + 11 builder tests. 216 tests, 0 failures. check.sh green locally.
- 2026-12-03: M7 interop corpus: 24 real-world-shaped .ics files (Google/Apple/Outlook + hand-written edge cases, fake data) under Tests/Interop + InteropCorpusTests (parse + round-trip each). 222 tests, 0 failures. check.sh green locally.
- 2026-12-03: M8 docs: docs/API.md API guide, CHANGELOG.md [0.1.0], README quick start, DocExampleTests (5) proving the documented API. 227 tests, 0 failures. check.sh green locally.
- 2026-12-03: moved to BITS-Freeware/swift-icalendar.
- 2026-12-04: Audit fixes: ASCII-only digit parsing, nesting limit, END/trailing/malformed-line errors, INTERVAL clamp, Recur.validate, gaveUp flag, Sendable, 5.10 CI job, vendored-data NOTICE. check.sh green.
