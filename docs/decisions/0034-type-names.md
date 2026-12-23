# 0034: Calendar, Component, Property, and ValidationIssue Start With ICal

## Context

0.1 has a public type named `Calendar`. A calendar app imports Foundation, whose `Calendar` it needs as well, and then has to write `ICALendar.Calendar` and `Foundation.Calendar` each time. `Component`, `Property`, and `ValidationIssue` are names that an app or a library such as swift-vcard has too.

## Decision

- The types are `ICalCalendar`, `ICalComponent`, `ICalProperty`, and `ICalValidationIssue`, as `ICalDate` and `ICalValue` already are.
- `Component`, `Property`, and `ValidationIssue` stay as deprecated aliases until 1.0. `Calendar` has none, because the alias would clash as the type did.

## Consequences

Code for 0.1 must write `ICalCalendar`. The compiler names the replacement for the others.
