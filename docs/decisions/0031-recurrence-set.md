# 0031 — RecurrenceSet: RDATE, EXDATE, RECURRENCE-ID

## Context

M5 requires, beyond the RRULE expansion engine (decision 0030), the
RDATE, EXDATE, and RECURRENCE-ID properties, exposed as a lazy sequence
with a range query. The `RecurrenceEngine` already expands a single RRULE
into a lazy chronological `Occurrences` sequence. The remaining work is to
layer the three override/exception properties on top of that engine.

Per RFC 5545:

- **RDATE** (3.8.5.1) specifies *additional* instances of the recurrence
  set. Its value is a comma-separated list of DATE or DATE-TIME (or PERIOD)
  values.
- **EXDATE** (3.8.5.2) specifies an *exception* list: instances of the
  recurrence set that are excluded. Same value shape as RDATE.
- **RECURRENCE-ID** (3.8.5.3) identifies a *specific instance* of the
  recurrence set that is being modified. In a real calendar the override is
  a separate VEVENT whose `RECURRENCE-ID` equals the original `DTSTART` of
  the instance being replaced, and whose own `DTSTART` is the new time.

## Decision

Add a `RecurrenceSet` type that layers RDATE/EXDATE/RECURRENCE-ID on top of
the `RecurrenceEngine`:

- **Model.** A `RecurrenceSet` holds:
  - `dtstart` (the base DTSTART), `rule` (optional RRULE), `zone` (optional
    resolved zone) — the same inputs the engine takes;
  - `rdates: [ICalDateTime]` — the RDATE values, normalized to the
    expansion's local wall-clock space and sorted;
  - `exdates: Set<ICalDateTime>` — the EXDATE values, normalized the same
    way;
  - `overrides: [(id: ICalDateTime, dtstart: ICalDateTime)]` — each
    RECURRENCE-ID override as (original instance time, new instance time),
    both normalized.
- **Normalization.** Every RDATE/EXDATE/override value is converted to the
  expansion's local wall-clock space (the same space the engine works in):
  a UTC value is converted through the zone when one is supplied; a
  floating value is used as written. This makes comparison against the
  engine's `Occurrence.local` values exact.
- **Semantics.** The final occurrence set is:
  1. the RRULE expansion (when a rule is present; otherwise just the
     base DTSTART),
  2. union the RDATE values,
  3. minus the EXDATE values,
  4. then for each override, remove the instance at `id` and add the
     instance at `dtstart` (a no-op add when `dtstart == id`).
- **Lazy sequence.** The set exposes a lazy chronological `Sequence`
  (`occurrences`) and a range query `occurrences(from:through:)`, matching
  the engine's API. The sequence is a lazy three-way merge of (a) the
  engine's lazy sequence, (b) the sorted RDATEs, and (c) the sorted
  override `dtstart`s, with EXDATE filtering and override-`id` removal
  applied during the merge. This keeps the sequence lazy (no full
  materialization) and chronological.
- **No rule.** When there is no RRULE, the "engine" contribution is just
  the single base DTSTART occurrence; the merge still works uniformly.

## Consequences

- `RecurrenceSet` is a thin, testable layer over `RecurrenceEngine`; the
  engine itself is unchanged.
- RDATE/EXDATE/RECURRENCE-ID values are parsed from the comma-separated
  DATE / DATE-TIME lists (PERIOD is not supported in this milestone; a
  PERIOD value yields nil for that element, which is dropped).
- The public API mirrors the engine: `RecurrenceSet(dtstart:rule:zone:
  rdates:exdates:overrides:)`, `.occurrences`, and
  `.occurrences(from:through:)`.
- Tests cover: RDATE adding instances, EXDATE removing instances,
  RECURRENCE-ID moving an instance, the combination of all three, and the
  no-rule case.
