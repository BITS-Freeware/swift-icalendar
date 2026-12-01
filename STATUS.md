# Status

- **Current milestone:** M4 (time zones)
- **Last done:** M3 complete: Component model (ordered properties + nested subcomponents), recursive parser, Calendar top-level parse/serialize with CRLF + 75-octet folding; unknown X- props/components round-trip. 80 tests, CI green (run 46550535634).
- **Next step:** M4: resolve TZID through the calendar's own VTIMEZONE first, then Foundation TimeZone; handle DST gaps/overlaps per RFC 5545.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. M1 done (content lines, property, TEXT escape), CI green.
- 2026-12-01: M2 done (value types), 72 tests, CI green.
- 2026-12-01: M3 done (components + calendar parse/serialize), 80 tests, CI green. Starting M4.
