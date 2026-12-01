# Status

- **Current milestone:** M5 (recurrence)
- **Last done:** M5 RecurrenceSet: RDATE/EXDATE/RECURRENCE-ID layered on the engine (decision 0031). Lazy chronological sequence + range query; UTC values normalized to the expansion's local wall clock; coincident instances emitted once; EXDATE never counts toward COUNT; overrides always win. 173 tests, 0 failures, check.sh green.
- **Next step:** M5 remainder: vendor recurrence vectors and record the counts in STATUS.md. (Engine split done; RecurrenceSet done.)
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
- 2026-12-01: M5 engine: 35 RFC examples pass, 163 tests green (7fcdbad). Next: split engine file, RDATE/EXDATE/RECURRENCE-ID, vendor vectors.
- 2026-12-01: Split RecurrenceEngine.swift (625 lines) into 4 files <400 lines each (d30879c). 163 tests green. Next: RDATE/EXDATE/RECURRENCE-ID as RecurrenceSet, vendor vectors.
- 2026-12-01: M5 RecurrenceSet: RDATE/EXDATE/RECURRENCE-ID layered on the engine (decision 0031), lazy sequence + range query. 173 tests green (a94b89a). Next: vendor recurrence vectors, record counts.
