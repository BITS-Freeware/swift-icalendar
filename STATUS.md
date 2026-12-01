# Status

- **Current milestone:** M2 (value types)
- **Last done:** M1 complete: unfolding/folding (75-octet, UTF-8 safe), property name/parameters/value, TEXT escaping. CI green (run 46549539693).
- **Next step:** M2: all RFC 5545 value types (BINARY, BOOLEAN, CAL-ADDRESS, DATE, DATE-TIME, DURATION, FLOAT, INTEGER, PERIOD, RECUR, TEXT, TIME, URI, UTC-OFFSET) with parse + serialize + invalid-input tests.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. M1 done (content lines, property, TEXT escape), CI green. Starting M2.
