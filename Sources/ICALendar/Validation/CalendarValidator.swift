/// A single RFC 5545 violation found by `CalendarValidator`.
public struct ICalValidationIssue: Sendable, Equatable {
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

/// Validates a parsed or built calendar against RFC 5545: the properties
/// that each component has to have and how many of them (section 3.6), the
/// type and the range of their values (sections 3.3 and 3.8), and the rules
/// between properties, such as an end that has to be after the start.
///
/// Properties and components that RFC 5545 and RFC 7986 don't define are
/// only checked for a valid name.
public enum CalendarValidator {
    /// Validates the calendar and returns all issues (empty if valid).
    public static func validate(_ calendar: ICalCalendar) -> [ICalValidationIssue] {
        var check = CalendarCheck(calendar)
        check.walk(calendar.root, path: calendar.root.name, parent: nil)
        return check.issues
    }
}

/// One pass over a calendar.
struct CalendarCheck {
    private(set) var issues: [ICalValidationIssue] = []
    /// The time zones that the calendar defines.
    let zones: Set<String>
    /// Whether the calendar is an iTIP message, which has rules of its own.
    private let hasMethod: Bool
    /// The component being checked.
    var path = ""

    init(_ calendar: ICalCalendar) {
        zones = Set(calendar.root.components("VTIMEZONE").compactMap { $0.property("TZID")?.text })
        hasMethod = calendar.root.property("METHOD") != nil
    }

    mutating func add(_ property: String?, _ message: String, _ severity: ICalValidationIssue.Severity = .error) {
        issues.append(ICalValidationIssue(path: path, property: property, message: message, severity: severity))
    }

    mutating func walk(_ component: ICalComponent, path: String, parent: String?) {
        self.path = path
        if !ASCII.isName(component.name) { add(nil, "\"\(component.name)\" is not a valid component name") }
        if let parents = ComponentRules.parents[component.name], !parents.contains(parent ?? "") {
            add(nil, "\(component.name) can't be " + (parent.map { "in \($0)" } ?? "the outermost component"))
        }
        checkCounts(component)
        for property in component.properties { checkProperty(property, in: component.name) }
        checkRelations(component)
        var index: [String: Int] = [:]
        for sub in component.subcomponents {
            let place = index[sub.name, default: 0]
            index[sub.name] = place + 1
            walk(sub, path: path + "/\(sub.name)[\(place)]", parent: component.name)
        }
    }

    // MARK: - Counts

    private mutating func checkCounts(_ component: ICalComponent) {
        guard let rules = ComponentRules.rules[component.name] else { return }
        var counts: [String: Int] = [:]
        for property in component.properties { counts[ASCII.uppercased(property.name), default: 0] += 1 }
        for name in rules.required where counts[name] == nil { add(name, "missing required property \(name)") }
        for name in rules.required + rules.once {
            if let count = counts[name], count > 1 { add(name, "property \(name) appears \(count) times (max 1)") }
        }
        if let count = counts["RRULE"], count > 1 {
            add("RRULE", "property RRULE should not appear more than once", .warning)
        }
    }

    // MARK: - Relations

    private mutating func checkRelations(_ component: ICalComponent) {
        func has(_ name: String) -> Bool { component.property(name) != nil }
        switch component.name {
        case "VCALENDAR":
            if component.subcomponents.isEmpty { add(nil, "VCALENDAR must contain at least one component") }
        case "VEVENT":
            if !has("DTSTART"), !hasMethod { add("DTSTART", "missing required property DTSTART") }
            checkEnd("DTEND", of: component)
        case "VTODO":
            if has("DURATION"), !has("DTSTART") { add("DTSTART", "a VTODO with a DURATION must have a DTSTART") }
            checkEnd("DUE", of: component)
        case "VFREEBUSY":
            checkOrder("DTEND", of: component)
        case "VTIMEZONE":
            if component.component("STANDARD") == nil, component.component("DAYLIGHT") == nil {
                add("STANDARD", "VTIMEZONE must contain at least one STANDARD or DAYLIGHT")
            }
        case "STANDARD", "DAYLIGHT":
            if let start = component.property("DTSTART"), start.tzid != nil || start.dateTime?.kind == .utc {
                add("DTSTART", "the DTSTART of \(component.name) must be a local time")
            }
        case "VALARM":
            checkAlarm(component)
        default:
            break
        }
        checkRecurrence(component)
    }

    private mutating func checkEnd(_ name: String, of component: ICalComponent) {
        if component.property(name) != nil, component.property("DURATION") != nil {
            add(name, "both \(name) and DURATION present (at most one)")
        }
        checkOrder(name, of: component)
        guard component.property("DTSTART")?.date != nil, let length = component.property("DURATION")?.duration,
              length.hours != 0 || length.minutes != 0 || length.seconds != 0 else { return }
        add("DURATION", "the DURATION of an all-day \(component.name) must be in days or weeks")
    }

    /// An end has the type of the start and comes after it.
    private mutating func checkOrder(_ name: String, of component: ICalComponent) {
        guard let start = component.property("DTSTART"), let end = component.property(name),
              let first = start.starts.first, let last = end.starts.first else { return }
        guard (start.date == nil) == (end.date == nil) else {
            add(name, "\(name) must have the same value type as DTSTART")
            return
        }
        if start.date == nil, (first.kind == .utc || start.tzid != nil) != (last.kind == .utc || end.tzid != nil) {
            add(name, "\(name) must be a floating time if and only if DTSTART is")
        } else if first.kind == last.kind, first.kind == .utc || start.tzid == end.tzid, last <= first {
            add(name, "\(name) must be later than DTSTART")
        }
    }

    private mutating func checkAlarm(_ alarm: ICalComponent) {
        if (alarm.property("REPEAT") == nil) != (alarm.property("DURATION") == nil) {
            let missing = alarm.property("REPEAT") == nil ? "REPEAT" : "DURATION"
            add(missing, "REPEAT and DURATION must occur together")
        }
        guard let action = alarm.property("ACTION").map({ ASCII.uppercased($0.value) }) else { return }
        let needed = ["DISPLAY": ["DESCRIPTION"], "EMAIL": ["DESCRIPTION", "SUMMARY", "ATTENDEE"]][action] ?? []
        for name in needed where alarm.property(name) == nil { add(name, "\(action) alarm must have a \(name)") }
        for name in needed + (action == "AUDIO" ? ["ATTACH"] : []) where name != "ATTENDEE" {
            let count = alarm.properties(name).count
            if count > 1 { add(name, "property \(name) appears \(count) times (max 1)") }
        }
    }

    /// The type of UNTIL depends on DTSTART (RFC 5545 section 3.3.10).
    private mutating func checkRecurrence(_ component: ICalComponent) {
        guard let rule = component.property("RRULE")?.recur, let until = rule.part("UNTIL")?.values.first,
              let start = component.property("DTSTART"), let first = start.starts.first else { return }
        let isZone = component.name == "STANDARD" || component.name == "DAYLIGHT"
        if start.date != nil {
            if ICalDate.parse(until) == nil { add("RRULE", "UNTIL must be a DATE, as DTSTART is") }
            return
        }
        guard let last = ICalDateTime.parse(until) else {
            if ICalDate.parse(until) != nil { add("RRULE", "UNTIL must be a DATE-TIME, as DTSTART is") }
            return
        }
        let needsUTC = isZone || first.kind == .utc || start.tzid != nil
        if (last.kind == .utc) != needsUTC {
            add("RRULE", needsUTC ? "UNTIL must be in UTC" : "UNTIL must be a floating time, as DTSTART is")
        }
    }
}
