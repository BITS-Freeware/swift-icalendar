# Status

- **Current milestone:** 0.2.0, released after the review of
  2026-12-23.
- **Last done:** a review of the whole library against RFC 5545, 6868, and 7986
  (decision 0033, 320 tests).
- **Next step:** the ideas below.
- **Blocked on:** nothing.

## Needs the Maintainer

- Decide whether to turn on the Swift 6 language mode, which is breaking.

## Ideas

- `RANGE=THISANDFUTURE`, which moves an occurrence and all later ones.
- SKIP from RFC 7529 (what happens to the 31st in a short month).
- Zone names from Windows, such as `W. Europe Standard Time`, for a calendar that
  has no VTIMEZONE for them.
- Two occurrences of one event at the same time (one moved onto another) are one
  in a `RecurrenceSet`.

## Notes

- Sources are in `Syntax`, `Values`, `Recurrence`, `TimeZones`, `Validation`, and
  `Building`.
- Build long texts as `[UInt8]`: changing `String.unicodeScalars` in place copies
  the string each time.

## Log

- 2026-12-23: review: UNTIL dates, time zones, durations, all-day dates, the
  validator, and a new recurrence engine. Tests: 281 -> 320.
- 2026-12-23: `Calendar`, `Component`, `Property`, and `ValidationIssue` now
  start with `ICal` (decision 0034).
- 2026-12-23: version 0.2.0.
- 2026-12-24: releases come from a workflow once CI passes on `main`.
- 2026-12-25: the README lists the web pages to keep current with each release.
- Older entries are in [docs/LOG.md](docs/LOG.md).
- 2026-12-29: the working guide says which cryptography may be added.
