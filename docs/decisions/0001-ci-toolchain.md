# 0001: CI uses the runner's preinstalled Swift toolchain

Context: `swift-actions/setup-swift` (latest release v2.4.0) does not support
the current `ubuntu-latest` image (Ubuntu 26.04), and the pinned Swift 5.10.1
toolchain crashes the compiler while building the Foundation interface on the
current `macos-latest` runner.

Decision: CI runs `scripts/check.sh` with the Swift toolchain that the GitHub
runner image ships (Swift 5.10 or newer on both `ubuntu-latest` and
`macos-latest`). No toolchain setup step. The package manifest stays at
swift-tools-version 5.10, so any newer toolchain the runners ship is fine.

Consequences: CI tracks the toolchains the runners provide, which changes
over time; a future toolchain could surface new warnings or errors. That is
acceptable for a new library and keeps the workflow free of a third-party
action with a moving support matrix.
