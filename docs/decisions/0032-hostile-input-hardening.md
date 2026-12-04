# 0032 Hostile-input hardening

## Context
An audit found input-reachable traps (force unwraps after `Character.isNumber`,
a VTIMEZONE year range, integer overflow in the recurrence engine, unbounded
recursion) and silent acceptance of truncated or malformed calendars.

## Decision
- Digits are ASCII-only everywhere. Nesting is limited (default 256,
  configurable). Truncated, trailing and colon-less input throws.
- The recurrence engine stays non-throwing for source compatibility. It
  clamps INTERVAL to 1...100000 and yields nothing for invalid or
  unsatisfiable rules; `Recur.validate()` is the throwing check, and
  `Occurrences.Iterator.gaveUp` reports the iteration cap.
- VTIMEZONE: yearly rules honor DTSTART and UNTIL. Only the first BYMONTH
  and the first BYDAY are used; COUNT and RDATE-only rules are not modelled.

## Consequences
Inputs that used to parse leniently now throw. Renaming `Calendar` and
Swift 6 language mode remain open maintainer decisions.
