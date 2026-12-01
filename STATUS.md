# Status

- **Current milestone:** M0 (skeleton and CI)
- **Last done:** M0 files committed (package, check.sh, CI, SOURCE.md); .build untracked; CI fixed to use runner toolchains (decision 0001).
- **Next step:** verify CI green on both OSes, then start M1 (content lines).
- **Blocked on:** nothing.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-11-30: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-11-30: M0 files added: Package.swift (ICALendar), scripts/check.sh, CI workflow, Tests/Vectors/SOURCE.md.
- 2026-12-01: CI red on both runners (setup-swift lacks Ubuntu 26.04; pinned 5.10.1 crashes on new macOS). Fixed: drop setup action, use runner toolchains (docs/decisions/0001).
