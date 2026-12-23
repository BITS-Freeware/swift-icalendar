# 0033: What the Validator, the Engine, and the Zones Take from the RFC

## Context

A review of the library against RFC 5545 found that some of its rules were
invented (a SUMMARY is not required), some were missing, and some were the
opposite of the RFC (the second of two equal local times). RFC 5545 also says two
things about an occurrence at a local time that doesn't exist: section 3.3.10
says in one paragraph that it MUST be ignored and not counted, and in another
that it is taken like any DATE-TIME, with the offset from before the gap.

## Decision

- The engine reads a rule once and then steps through its periods with whole
  numbers. The candidates of a period are counted, not listed.
- An occurrence of a rule at a time that doesn't exist is ignored, as before: that
  paragraph has the MUST. A DTSTART, an RDATE, or a changed occurrence at such a
  time was written by someone, so it is moved forward (section 3.3.5).
- UNTIL as a DATE next to a DTSTART with a time, which RFC 5545 doesn't allow,
  includes that whole day.
- `Recur.validate()` follows the table in section 3.3.10. The engine still applies
  the parts that the table rules out, because the meaning is evident and files
  have them. It doesn't guess at an RSCALE or a SKIP of RFC 7529.
- A VTIMEZONE is a list of onsets. Rules without an end are listed for 1900 to
  2100 and worked out year by year beyond that. This replaces the simplified
  model in decision 0032.
- The validator has only rules that are in RFC 5545 or RFC 7986, as errors where
  the RFC says MUST. Properties that neither defines are checked for their name.
- Reading is lenient and keeps names as they are, such as those with a `_`.
  Writing never lets a name or a value change the structure.

## Consequences

- Calendars that were reported before are fine now, and the other way around.
- BYWEEKNO without BYDAY still selects all seven days, as python-dateutil and its
  test vectors do. The RFC could also be read as the weekday of DTSTART.
- Where the engine and python-dateutil disagree, which 4,800 random rules showed
  in two kinds of case, the engine follows ISO 8601 weeks and takes BYSETPOS from the
  whole first week.
