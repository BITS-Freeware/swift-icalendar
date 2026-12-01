# Status

- **Current milestone:** M1 (content lines)
- **Last done:** M0 complete: package, scripts/check.sh, CI green on ubuntu-latest and macos-latest (run 46548921592, 2026-12-01).
- **Next step:** M1: unfolding/folding (75 octets, UTF-8 safe), property name, parameters, value, TEXT escaping.
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
- 2026-12-01: M0 done, CI green. Starting M1.
