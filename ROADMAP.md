# Roadmap

Goal: `swift-icalendar` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that reads and writes RFC 5545 iCalendar data and expands recurrence rules correctly, including RFC 7529 non-Gregorian rules only as a later option.

Fixed choices: Swift Package Manager only; Foundation only; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`; the repository is public, so hosted runners are free).

Oracles: the examples in RFC 5545 (section 3.8.5.3 recurrence examples especially), and recurrence test vectors from python-dateutil's `rrule` tests and libical's test data (both permissively licensed; vendor the cases you use under `Tests/Vectors/` with a `SOURCE.md` naming each upstream file, commit and license). Never copy upstream code, only test data.

## M0: Skeleton and CI
Package `ICalendar`, `scripts/check.sh`, CI, `Tests/Vectors/SOURCE.md`.
Done when: check passes locally and on CI.

## M1: Content lines
Unfolding and folding (75 octets, UTF-8 safe), property name, parameters (quoted, multi-valued), value; escaping rules for TEXT.
Done when: tests cover folding edge cases and every escape.

## M2: Value types
All RFC 5545 value types: BINARY, BOOLEAN, CAL-ADDRESS, DATE, DATE-TIME (floating, UTC, TZID), DURATION, FLOAT, INTEGER, PERIOD, RECUR, TEXT, TIME, URI, UTC-OFFSET.
Done when: each type parses and serializes, with tests for each, including invalid input.

## M3: Components
VCALENDAR, VEVENT, VTODO, VJOURNAL, VFREEBUSY, VTIMEZONE (STANDARD/DAYLIGHT), VALARM; unknown X- and IANA properties and components kept for round-trip.
Done when: every example calendar in RFC 5545 parses and round-trips byte-for-byte after normalization.

## M4: Time zones
Resolve TZID through the calendar's own VTIMEZONE first, then Foundation's `TimeZone`; handle gaps and overlaps the way RFC 5545 says.
Done when: tests cover DST transitions in both directions for at least three zones.

## M5: Recurrence
RRULE (every FREQ and BY* part, COUNT, UNTIL, WKST, BYSETPOS), RDATE, EXDATE, and RECURRENCE-ID overrides, as a lazy sequence with a range query.
Done when: every RFC 5545 recurrence example and every vendored vector passes. Record the counts in `STATUS.md`.

## M6: Writer and validation
Build calendars in code; a validator that reports RFC violations (missing UID/DTSTAMP, bad property counts) as warnings or errors.
Done when: tests cover each rule the validator checks.

## M7: Interop corpus
A corpus of real-world-shaped calendars (Google, Apple, Outlook exports, written by hand with fake data) that parse and round-trip.
Done when: at least 20 such files pass.

## M8: Documentation and 0.1.0
API guide with examples, `CHANGELOG.md`, tag `v0.1.0`.
Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
