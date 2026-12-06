# Test vector sources

Vendored test data lives in this directory. Each vendored file must name
its upstream source (project, file, commit) and license in this file.
Only test data is vendored, never upstream code.

## Recurrence expansion vectors

- `rrule_vectors.json` — 214 floating (naive) recurrence-expansion cases:
  a DTSTART + RRULE and the expected occurrence list.
- `set_vectors.json` — 3 recurrence-set cases (single rule + RDATE/EXDATE).

Source: python-dateutil, `tests/test_rrule.py`, master commit
`261e2913961865300032cf30df1d59f4f0ff6f1a` (2026-11-18). License: BSD-3
(upstream's own license applies to these data files; see `NOTICE` in this
directory). The cases were extracted from the
`RRuleTest` and `RRuleSetTest` classes and re-verified against the
installed python-dateutil 4.0.0 (0 mismatches). Only the floating,
RFC-5545 cases are vendored: timezone-aware cases and dateutil-specific
extensions (`BYEASTER`, `CACHE`) are excluded, as are non-expansion tests
(slicing, `.after()`/`.xafter()`, pickling).
