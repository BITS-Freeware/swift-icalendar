# Status

- **Current milestone:** 0.2.0, ready for release after the review of
  2026-12-23.
- **Last done:** a review of the whole library against RFC 5545, 6868, and 7986
  (decision 0033, 320 tests).
- **Next step:** release 0.2.0, then the ideas below.
- **Blocked on:** nothing.

## Needs the Maintainer

- Release 0.2.0. The CHANGELOG has the list.
- Decide whether to rename `Calendar`, which has the same name as Foundation's,
  and other types with names that are common in an app (`Component`, `Property`,
  and `Occurrence`), and whether to turn on the Swift 6 language mode. Both are
  breaking.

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
- Older entries are in [docs/LOG.md](docs/LOG.md).
