# Status

- **Current milestone:** M5 (recurrence)
- **Last done:** M4 complete: VTIMEZONE-based time zone resolution (TZID via the calendar's own VTIMEZONE, else Foundation TimeZone), DST gap (shift forward) / overlap (pick earlier) handling, transition table from STANDARD/DAYLIGHT RRULEs. Tests cover DST transitions in both directions for three zones (US-Eastern, Europe/Berlin, Australia/Sydney). 90 tests, CI green.
- **Next step:** M5 engine fixes DONE (verified against python-dateutil 4.0.0 + Python isocalendar): (1) sub-daily path now steps time by `interval` in the frequency unit and honors BYHOUR/BYMINUTE/BYSECOND; (2) monthly period-0 anchors DTSTART as first occurrence (only days >= DTSTART in start month); (3) `filterDates` ANDs BYDAY+BYMONTHDAY for MONTHLY/YEARLY too; (4) BYSETPOS selects the Nth *matching* day. Corrected 5 wrong test expectations (testDailyUntilUTC 92→113, testDstGapSkipped drop 03-11 end 03-15, testIsoWeekNumber 1999-12-31=52/1998-01-01=1, testMinutelyByHour BYHOUR=10→next-day 10:00/10:15, testThirdInstanceBySetPos Oct 7/Nov 6). Added RFC 5545 §3.8.5.3 example tests (35 examples, docs/rfc5545-recurrence-examples.md). Next: split RecurrenceEngine.swift (584 lines) into files <400, then RDATE/EXDATE/RECURRENCE-ID in a RecurrenceSet, vendor vectors, record counts.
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
