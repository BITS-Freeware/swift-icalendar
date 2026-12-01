# Status

- **Current milestone:** M3 (calendar structure)
- **Last done:** M2 complete: all RFC 5545 value types (DATE, TIME, DATE-TIME, DURATION, UTC-OFFSET, PERIOD, BOOLEAN, INTEGER, FLOAT, TEXT, URI, BINARY, CAL-ADDRESS, RECUR) with parse/serialize/invalid tests. 72 tests, CI green (run 46549539693).
- **Next step:** M3: calendar object model — VCALENDAR, VEVENT, VTODO, VJOURNAL, VALARM, VTIMEZONE, components, properties, and parse/serialize of a full calendar.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. M1 done (content lines, property, TEXT escape), CI green.
- 2026-12-01: M2 done (value types), 72 tests, CI green. Starting M3.
