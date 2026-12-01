# Status

- **Current milestone:** M5 (recurrence)
- **Last done:** M4 complete: VTIMEZONE-based time zone resolution (TZID via the calendar's own VTIMEZONE, else Foundation TimeZone), DST gap (shift forward) / overlap (pick earlier) handling, transition table from STANDARD/DAYLIGHT RRULEs. Tests cover DST transitions in both directions for three zones (US-Eastern, Europe/Berlin, Australia/Sydney). 90 tests, CI green.
- **Next step:** M5: RRULE (every FREQ and BY* part, COUNT, UNTIL, WKST, BYSETPOS), RDATE, EXDATE, RECURRENCE-ID overrides, as a lazy sequence with a range query.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. M1 done (content lines, property, TEXT escape), CI green.
- 2026-12-01: M2 done (value types), 72 tests, CI green.
- 2026-12-01: M3 done (components + calendar parse/serialize), 80 tests, CI green.
- 2026-12-01: M4 done (time zones: VTIMEZONE resolution + DST gap/overlap; 3 zones both directions). Fixed negative BYDAY parsing. 90 tests, CI green. Starting M5.
