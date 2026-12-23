/// The properties of each component (RFC 5545 section 3.6 and RFC 7986).
struct ComponentRules: Sendable {
    /// There exactly once.
    let required: [String]
    /// There at most once.
    let once: [String]

    private init(required: String, once: String) {
        self.required = required.split(separator: " ").map(String.init)
        self.once = once.split(separator: " ").map(String.init)
    }

    /// Where a component can be.
    static let parents: [String: Set<String>] = [
        "VCALENDAR": [""],
        "VEVENT": ["VCALENDAR"],
        "VTODO": ["VCALENDAR"],
        "VJOURNAL": ["VCALENDAR"],
        "VFREEBUSY": ["VCALENDAR"],
        "VTIMEZONE": ["VCALENDAR"],
        "STANDARD": ["VTIMEZONE"],
        "DAYLIGHT": ["VTIMEZONE"],
        "VALARM": ["VEVENT", "VTODO"],
    ]

    static let rules: [String: ComponentRules] = [
        "VCALENDAR": .init(required: "PRODID VERSION",
                           once: "CALSCALE METHOD UID LAST-MODIFIED URL REFRESH-INTERVAL SOURCE COLOR"),
        "VEVENT": .init(required: "DTSTAMP UID",
                        once: "DTSTART CLASS CREATED DESCRIPTION GEO LAST-MODIFIED LOCATION ORGANIZER PRIORITY "
                            + "SEQUENCE STATUS SUMMARY TRANSP URL RECURRENCE-ID DTEND DURATION COLOR"),
        "VTODO": .init(required: "DTSTAMP UID",
                       once: "CLASS COMPLETED CREATED DESCRIPTION DTSTART GEO LAST-MODIFIED LOCATION ORGANIZER "
                           + "PERCENT-COMPLETE PRIORITY RECURRENCE-ID SEQUENCE STATUS SUMMARY URL DUE DURATION COLOR"),
        "VJOURNAL": .init(required: "DTSTAMP UID",
                          once: "CLASS CREATED DTSTART LAST-MODIFIED ORGANIZER RECURRENCE-ID SEQUENCE STATUS "
                              + "SUMMARY URL COLOR"),
        "VFREEBUSY": .init(required: "DTSTAMP UID", once: "CONTACT DTSTART DTEND ORGANIZER URL"),
        "VTIMEZONE": .init(required: "TZID", once: "LAST-MODIFIED TZURL"),
        "STANDARD": .init(required: "DTSTART TZOFFSETTO TZOFFSETFROM", once: ""),
        "DAYLIGHT": .init(required: "DTSTART TZOFFSETTO TZOFFSETFROM", once: ""),
        "VALARM": .init(required: "ACTION TRIGGER", once: "DURATION REPEAT"),
    ]

    /// The values that STATUS can have (RFC 5545 section 3.8.1.11).
    static let statuses: [String: Set<String>] = [
        "VEVENT": ["TENTATIVE", "CONFIRMED", "CANCELLED"],
        "VTODO": ["NEEDS-ACTION", "COMPLETED", "IN-PROCESS", "CANCELLED"],
        "VJOURNAL": ["DRAFT", "FINAL", "CANCELLED"],
    ]
}

/// The type of a property's value (RFC 5545 section 3.8).
enum PropertyType {
    /// Any text, a text in which a comma has to be escaped, and a list of
    /// texts.
    case any, text, textList
    /// A DATE-TIME that has to be in UTC.
    case timestamp
    /// A DATE-TIME, or a DATE with `VALUE=DATE`.
    case start
    /// A list of those, or of PERIODs for RDATE.
    case starts
    case duration, trigger, periods, recur, offset, geo
    case integer(ClosedRange<Int>)
    case oneOf(Set<String>)

    /// The type of a property, or `nil` for one that isn't known here.
    static func of(_ name: String, in component: String) -> PropertyType? {
        name == "STATUS" ? ComponentRules.statuses[component].map(oneOf) : types[name]
    }

    private static let int32 = 0...Int(Int32.max)

    private static let types: [String: PropertyType] = [
        "VERSION": .oneOf(["2.0"]), "CALSCALE": .oneOf(["GREGORIAN"]), "PRODID": .any, "UID": .any,
        "DTSTAMP": .timestamp, "CREATED": .timestamp, "LAST-MODIFIED": .timestamp, "COMPLETED": .timestamp,
        "DTSTART": .start, "DTEND": .start, "DUE": .start, "RECURRENCE-ID": .start,
        "RDATE": .starts, "EXDATE": .starts, "RRULE": .recur,
        "DURATION": .duration, "REFRESH-INTERVAL": .duration, "TRIGGER": .trigger, "FREEBUSY": .periods,
        "SUMMARY": .text, "DESCRIPTION": .text, "LOCATION": .text, "COMMENT": .text, "CONTACT": .text, "TZNAME": .text,
        "CATEGORIES": .textList, "RESOURCES": .textList,
        "TRANSP": .oneOf(["OPAQUE", "TRANSPARENT"]), "GEO": .geo,
        "PRIORITY": .integer(0...9), "PERCENT-COMPLETE": .integer(0...100),
        "SEQUENCE": .integer(int32), "REPEAT": .integer(int32),
        "TZOFFSETFROM": .offset, "TZOFFSETTO": .offset,
    ]
}
