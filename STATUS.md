# Status

- **Current milestone:** M5 (recurrence)
- **Last done:** M5 engine: all 35 RFC 5545 §3.8.5.3 examples pass (docs/rfc5545-recurrence-examples.md, ground truth python-dateutil 4.0.0). Fixes: YEARLY ordinal BYDAY = Nth weekday of the year; BYSETPOS ranks the full period set before the DTSTART filter (filter moved from generators into nextPeriodic); YEARLY+BYMONTH-only applies DTSTART day to each BYMONTH month; existsLocal tests both offset candidates around a transition (valid post-spring-forward times no longer treated as gaps); corrected testUtcDtstartAnchoredToZone to 03:30 EDT. 163 tests, 0 failures, check.sh green. Decision: docs/decisions/0030.
- **Next step:** M5 remainder: (1) RDATE/EXDATE/RECURRENCE-ID as a RecurrenceSet with a range query; (2) vendor recurrence vectors; record counts in STATUS.md. (Split done: RecurrenceEngine.swift 625→4 files <400 lines each.)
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
