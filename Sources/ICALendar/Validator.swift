/// A single RFC 5545 violation found by `CalendarValidator`.
public struct ValidationIssue: Sendable, Equatable {
    public enum Severity: String, Equatable, Sendable {
        case error    // a MUST/MUST-NOT violation
        case warning  // a SHOULD/SHOULD-NOT violation
    }

    /// The component path, e.g. `VCALENDAR/VEVENT[0]`.
    public let path: String
    /// The property the issue is about, if any.
    public let property: String?
    /// A human-readable description.
    public let message: String
    public let severity: Severity
}

/// Validates a parsed or built calendar against the RFC 5545 component
/// property requirements (required properties, maximum counts, and a few
/// cross-property rules). Returns one issue per violation.
public enum CalendarValidator {

    private struct Rule {
        let property: String
        let min: Int   // minimum occurrences (0 = optional)
        let max: Int   // maximum occurrences (0 = unlimited)
        let severity: ValidationIssue.Severity
    }

    /// Validates the calendar and returns all issues (empty if valid).
    public static func validate(_ calendar: Calendar) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        walk(calendar.root, path: "VCALENDAR", into: &issues)
        return issues
    }

    // MARK: - Walk

    private static func walk(_ component: Component, path: String, into issues: inout [ValidationIssue]) {
        // 1. Count properties in this component.
        var counts: [String: Int] = [:]
        for item in component.items {
            if case .property(let p) = item {
                counts[p.name, default: 0] += 1
            }
        }

        // 2. Apply the table rules for this component type.
        for rule in rules(for: component.name) {
            let n = counts[rule.property, default: 0]
            if n < rule.min {
                issues.append(issue(path: path, property: rule.property,
                                    message: "missing required property \(rule.property)",
                                    severity: rule.severity))
            } else if rule.max > 0 && n > rule.max {
                issues.append(issue(path: path, property: rule.property,
                                    message: "property \(rule.property) appears \(n) times (max \(rule.max))",
                                    severity: rule.severity))
            }
        }

        // 3. Cross-property rules.
        crossRules(component: component, path: path, counts: counts, into: &issues)

        // 4. Recurse into subcomponents.
        var index: [String: Int] = [:]
        for item in component.items {
            if case .component(let sub) = item {
                let i = index[sub.name, default: 0]
                index[sub.name] = i + 1
                walk(sub, path: path + "/" + sub.name + "[" + String(i) + "]", into: &issues)
            }
        }
    }

    private static func issue(path: String, property: String?, message: String,
                              severity: ValidationIssue.Severity) -> ValidationIssue {
        ValidationIssue(path: path, property: property, message: message, severity: severity)
    }

    // MARK: - Cross-property rules

    private static func crossRules(component: Component, path: String,
                                   counts: [String: Int], into issues: inout [ValidationIssue]) {
        switch component.name {
        case "VEVENT", "VTODO":
            // At most one of DTEND/DURATION (VEVENT) or DUE/DURATION (VTODO).
            let endProp = component.name == "VEVENT" ? "DTEND" : "DUE"
            if counts[endProp, default: 0] > 0 && counts["DURATION", default: 0] > 0 {
                issues.append(issue(path: path, property: endProp,
                                    message: "both \(endProp) and DURATION present (at most one)",
                                    severity: .warning))
            }
        case "VTIMEZONE":
            // At least one STANDARD or DAYLIGHT.
            let std = counts["STANDARD", default: 0]
            let day = counts["DAYLIGHT", default: 0]
            if std + day == 0 {
                issues.append(issue(path: path, property: "STANDARD",
                                    message: "VTIMEZONE must contain at least one STANDARD or DAYLIGHT",
                                    severity: .error))
            }
        case "VALARM":
            // DISPLAY/AUDIO/EMAIL alarms SHOULD have a SUMMARY.
            let action = component.properties.first { $0.name == "ACTION" }?.value
            if let action, ["DISPLAY", "AUDIO", "EMAIL"].contains(action),
               counts["SUMMARY", default: 0] == 0 {
                issues.append(issue(path: path, property: "SUMMARY",
                                    message: "\(action) alarm should have a SUMMARY",
                                    severity: .warning))
            }
        default:
            break
        }
    }

    // MARK: - Rule tables (RFC 5545 §3.6–3.8)

    private static func rules(for name: String) -> [Rule] {
        let e: ValidationIssue.Severity = .error
        let w: ValidationIssue.Severity = .warning
        switch name {
        case "VCALENDAR":
            return [
                Rule(property: "VERSION", min: 1, max: 1, severity: e),
                Rule(property: "PRODID", min: 1, max: 1, severity: e),
                Rule(property: "CALSCALE", min: 0, max: 1, severity: e),
                Rule(property: "METHOD", min: 0, max: 1, severity: e),
            ]
        case "VEVENT":
            return [
                Rule(property: "UID", min: 1, max: 1, severity: e),
                Rule(property: "DTSTAMP", min: 1, max: 1, severity: e),
                Rule(property: "DTSTART", min: 1, max: 1, severity: e),
                Rule(property: "SUMMARY", min: 1, max: 1, severity: w),
                Rule(property: "DESCRIPTION", min: 0, max: 1, severity: w),
                Rule(property: "LOCATION", min: 0, max: 1, severity: w),
                Rule(property: "DTEND", min: 0, max: 1, severity: e),
                Rule(property: "DURATION", min: 0, max: 1, severity: e),
                Rule(property: "STATUS", min: 0, max: 1, severity: e),
                Rule(property: "TRANSP", min: 0, max: 1, severity: e),
                Rule(property: "SEQUENCE", min: 0, max: 1, severity: e),
                Rule(property: "ORGANIZER", min: 0, max: 1, severity: e),
                Rule(property: "CATEGORIES", min: 0, max: 1, severity: e),
                Rule(property: "CLASS", min: 0, max: 1, severity: e),
                Rule(property: "PRIORITY", min: 0, max: 1, severity: e),
                Rule(property: "URL", min: 0, max: 1, severity: e),
                Rule(property: "COMMENT", min: 0, max: 1, severity: e),
                Rule(property: "RELATED-TYPE", min: 0, max: 1, severity: e),
                Rule(property: "RECURRENCE-ID", min: 0, max: 1, severity: e),
                Rule(property: "EXDATE", min: 0, max: 0, severity: e),
                Rule(property: "RDATE", min: 0, max: 0, severity: e),
                Rule(property: "RRULE", min: 0, max: 1, severity: e),
                Rule(property: "ATTENDEE", min: 0, max: 0, severity: e),
            ]
        case "VTODO":
            return [
                Rule(property: "UID", min: 1, max: 1, severity: e),
                Rule(property: "DTSTAMP", min: 1, max: 1, severity: e),
                Rule(property: "DTSTART", min: 0, max: 1, severity: e),
                Rule(property: "DUE", min: 0, max: 1, severity: e),
                Rule(property: "DURATION", min: 0, max: 1, severity: e),
                Rule(property: "SUMMARY", min: 1, max: 1, severity: w),
                Rule(property: "DESCRIPTION", min: 0, max: 1, severity: w),
                Rule(property: "LOCATION", min: 0, max: 1, severity: w),
                Rule(property: "STATUS", min: 0, max: 1, severity: e),
                Rule(property: "TRANSP", min: 0, max: 1, severity: e),
                Rule(property: "SEQUENCE", min: 0, max: 1, severity: e),
                Rule(property: "ORGANIZER", min: 0, max: 1, severity: e),
                Rule(property: "CATEGORIES", min: 0, max: 1, severity: e),
                Rule(property: "CLASS", min: 0, max: 1, severity: e),
                Rule(property: "PRIORITY", min: 0, max: 1, severity: e),
                Rule(property: "URL", min: 0, max: 1, severity: e),
                Rule(property: "COMMENT", min: 0, max: 1, severity: e),
                Rule(property: "RELATED-TYPE", min: 0, max: 1, severity: e),
                Rule(property: "RECURRENCE-ID", min: 0, max: 1, severity: e),
                Rule(property: "EXDATE", min: 0, max: 0, severity: e),
                Rule(property: "RDATE", min: 0, max: 0, severity: e),
                Rule(property: "RRULE", min: 0, max: 1, severity: e),
                Rule(property: "ATTENDEE", min: 0, max: 0, severity: e),
                Rule(property: "COMPLETED", min: 0, max: 1, severity: e),
                Rule(property: "PERCENT-COMPLETE", min: 0, max: 1, severity: e),
            ]
        case "VJOURNAL":
            return [
                Rule(property: "UID", min: 1, max: 1, severity: e),
                Rule(property: "DTSTAMP", min: 1, max: 1, severity: e),
                Rule(property: "DTSTART", min: 0, max: 1, severity: e),
                Rule(property: "SUMMARY", min: 1, max: 1, severity: w),
                Rule(property: "DESCRIPTION", min: 0, max: 1, severity: w),
                Rule(property: "LOCATION", min: 0, max: 1, severity: w),
                Rule(property: "STATUS", min: 0, max: 1, severity: e),
                Rule(property: "SEQUENCE", min: 0, max: 1, severity: e),
                Rule(property: "ORGANIZER", min: 0, max: 1, severity: e),
                Rule(property: "CATEGORIES", min: 0, max: 1, severity: e),
                Rule(property: "CLASS", min: 0, max: 1, severity: e),
                Rule(property: "URL", min: 0, max: 1, severity: e),
                Rule(property: "COMMENT", min: 0, max: 1, severity: e),
                Rule(property: "RELATED-TYPE", min: 0, max: 1, severity: e),
                Rule(property: "ATTENDEE", min: 0, max: 0, severity: e),
            ]
        case "VTIMEZONE":
            return [
                Rule(property: "TZID", min: 1, max: 1, severity: e),
                Rule(property: "STANDARD", min: 0, max: 0, severity: e),
                Rule(property: "DAYLIGHT", min: 0, max: 0, severity: e),
            ]
        case "STANDARD", "DAYLIGHT":
            return [
                Rule(property: "DTSTART", min: 1, max: 1, severity: e),
                Rule(property: "TZOFFSETTO", min: 1, max: 1, severity: e),
                Rule(property: "TZOFFSETFROM", min: 1, max: 1, severity: e),
                Rule(property: "TZNAME", min: 0, max: 1, severity: w),
                Rule(property: "RDATE", min: 0, max: 0, severity: e),
                Rule(property: "RRULE", min: 0, max: 1, severity: e),
            ]
        case "VALARM":
            return [
                Rule(property: "ACTION", min: 1, max: 1, severity: e),
                Rule(property: "TRIGGER", min: 1, max: 1, severity: e),
                Rule(property: "REPEAT", min: 0, max: 0, severity: e),
                Rule(property: "DURATION", min: 0, max: 1, severity: e),
                Rule(property: "SUMMARY", min: 0, max: 1, severity: w),
                Rule(property: "DESCRIPTION", min: 0, max: 1, severity: w),
                Rule(property: "ATTENDEE", min: 0, max: 0, severity: e),
                Rule(property: "ATTACH", min: 0, max: 0, severity: e),
            ]
        case "VFREEBUSY":
            return [
                Rule(property: "UID", min: 1, max: 1, severity: e),
                Rule(property: "DTSTAMP", min: 1, max: 1, severity: e),
                Rule(property: "DTSTART", min: 1, max: 1, severity: e),
                Rule(property: "DTEND", min: 1, max: 1, severity: e),
                Rule(property: "FBTYPE", min: 0, max: 1, severity: e),
                Rule(property: "ORGANIZER", min: 0, max: 1, severity: e),
                Rule(property: "CONTACT", min: 0, max: 1, severity: w),
                Rule(property: "URL", min: 0, max: 1, severity: e),
                Rule(property: "COMMENT", min: 0, max: 1, severity: w),
                Rule(property: "ATTENDEE", min: 0, max: 0, severity: e),
            ]
        default:
            return []
        }
    }
}
