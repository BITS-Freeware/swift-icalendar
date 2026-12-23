# 0032 Hostile-input hardening

## Context
An audit found input-reachable traps (force unwraps after `Character.isNumber`,
a VTIMEZONE year range, integer overflow in the recurrence engine, unbounded
recursion) and silent acceptance of truncated or malformed calendars.

## Decision
- Digits are ASCII-only everywhere. Nesting is limited (default 256,
  configurable). Truncated, trailing and colon-less input throws.
- The recurrence engine stays non-throwing for source compatibility. It
  treats a non-positive INTERVAL as 1, stops after year 9999, and yields
  nothing for invalid rules or rules with no match in a 400-year cycle; `Recur.validate()` is the throwing check, and
  `Occurrences.Iterator.gaveUp` reports the iteration cap.
- VTIMEZONE (superseded by decision 0033): yearly rules honor DTSTART and UNTIL. Only the first BYMONTH
  and the first BYDAY are used; COUNT and RDATE-only rules are not modelled.

## Consequences
Inputs that used to parse leniently now throw. Renaming `Calendar` and
Swift 6 language mode remain open maintainer decisions.
