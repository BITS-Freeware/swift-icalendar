#!/bin/sh
# Runs exactly what CI runs: build and test.
set -eu
cd "$(dirname "$0")/.."
swift build
swift test
