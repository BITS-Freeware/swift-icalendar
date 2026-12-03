/// A fluent builder for iCalendar components and full calendars.
///
/// The builder wraps `Component` and offers typed helpers for the common
/// property/value combinations, so a calendar can be constructed in code
/// without hand-assembling `Property` values. The underlying `Component`
/// is still reachable via `component` for anything the helpers don't cover.
public final class ComponentBuilder {
    public var component: Component

    public init(_ name: String) {
        self.component = Component(name: name)
    }

    // MARK: - Generic property helpers

    /// Adds a plain property with a raw (already-escaped) value.
    @discardableResult
    public func property(_ name: String, _ value: String) -> Self {
        component.items.append(.property(Property(name: name, value: value)))
        return self
    }

    /// Adds a TEXT property, escaping the raw text per RFC 5545 3.3.11.
    @discardableResult
    public func text(_ name: String, _ value: String) -> Self {
        component.items.append(.property(Property(name: name, value: TextEscape.escape(value))))
        return self
    }

    /// Adds a DATE-TIME property, optionally in a named time zone.
    @discardableResult
    public func dateTime(_ name: String, _ value: ICalDateTime, tzid: String? = nil) -> Self {
        var params: [Property.Parameter] = []
        if let tzid { params.append(Property.Parameter(name: "TZID", values: [tzid])) }
        component.items.append(.property(Property(name: name, parameters: params, value: value.description)))
        return self
    }

    /// Adds a DATE property.
    @discardableResult
    public func date(_ name: String, _ value: ICalDate) -> Self {
        component.items.append(.property(Property(name: name, value: value.description)))
        return self
    }

    /// Adds a DURATION property.
    @discardableResult
    public func duration(_ name: String, _ value: ICalDuration) -> Self {
        component.items.append(.property(Property(name: name, value: value.description)))
        return self
    }

    /// Adds a recurrence rule (RRULE) or set (RDATE/EXDATE) property.
    @discardableResult
    public func recur(_ name: String, _ value: Recur) -> Self {
        component.items.append(.property(Property(name: name, value: value.description)))
        return self
    }

    /// Adds a BOOLEAN property.
    @discardableResult
    public func boolean(_ name: String, _ value: Bool) -> Self {
        component.items.append(.property(Property(name: name, value: ICalValue.Boolean(value).description)))
        return self
    }

    /// Adds an INTEGER property.
    @discardableResult
    public func integer(_ name: String, _ value: Int) -> Self {
        component.items.append(.property(Property(name: name, value: ICalValue.Integer(value).description)))
        return self
    }

    /// Adds a property with a single named parameter and a raw value.
    @discardableResult
    public func property(_ name: String, parameter: (String, String), value: String) -> Self {
        let p = Property.Parameter(name: parameter.0, values: [parameter.1])
        component.items.append(.property(Property(name: name, parameters: [p], value: value)))
        return self
    }

    /// Adds a nested subcomponent.
    @discardableResult
    public func subcomponent(_ builder: ComponentBuilder) -> Self {
        component.items.append(.component(builder.component))
        return self
    }

    // MARK: - Named helpers (common properties)

    @discardableResult public func version(_ v: String) -> Self { property("VERSION", v) }
    @discardableResult public func prodID(_ v: String) -> Self { property("PRODID", v) }
    @discardableResult public func calScale(_ v: String) -> Self { property("CALSCALE", v) }
    @discardableResult public func method(_ v: String) -> Self { property("METHOD", v) }
    @discardableResult public func uid(_ v: String) -> Self { property("UID", v) }
    @discardableResult public func dtstamp(_ v: ICalDateTime) -> Self { dateTime("DTSTAMP", v) }
    @discardableResult public func dtstamp(_ v: String) -> Self { property("DTSTAMP", v) }
    @discardableResult public func summary(_ v: String) -> Self { text("SUMMARY", v) }
    @discardableResult public func description(_ v: String) -> Self { text("DESCRIPTION", v) }
    @discardableResult public func location(_ v: String) -> Self { text("LOCATION", v) }
    @discardableResult public func dtstart(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("DTSTART", v, tzid: tzid) }
    @discardableResult public func dtstart(_ v: ICalDate) -> Self { date("DTSTART", v) }
    @discardableResult public func dtend(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("DTEND", v, tzid: tzid) }
    @discardableResult public func dtend(_ v: ICalDate) -> Self { date("DTEND", v) }
    @discardableResult public func rrule(_ v: Recur) -> Self { recur("RRULE", v) }
    @discardableResult public func rdate(_ v: Recur) -> Self { recur("RDATE", v) }
    @discardableResult public func exdate(_ v: Recur) -> Self { recur("EXDATE", v) }
    @discardableResult public func recurrenceID(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("RECURRENCE-ID", v, tzid: tzid) }
    @discardableResult public func organizer(_ v: String) -> Self { property("ORGANIZER", v) }
    @discardableResult public func attendee(_ v: String, role: String = "REQ-PARTICIPANT", partStat: String? = nil) -> Self {
        var params: [Property.Parameter] = [Property.Parameter(name: "ROLE", values: [role])]
        if let partStat { params.append(Property.Parameter(name: "PARTSTAT", values: [partStat])) }
        component.items.append(.property(Property(name: "ATTENDEE", parameters: params, value: v)))
        return self
    }
    @discardableResult public func due(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("DUE", v, tzid: tzid) }
    @discardableResult public func completed(_ v: ICalDateTime) -> Self { dateTime("COMPLETED", v) }
    @discardableResult public func percentComplete(_ v: Int) -> Self { integer("PERCENT-COMPLETE", v) }
    @discardableResult public func action(_ v: String) -> Self { property("ACTION", v) }
    @discardableResult public func trigger(_ v: String) -> Self { property("TRIGGER", v) }
    @discardableResult public func repeatCount(_ v: Int) -> Self { integer("REPEAT", v) }
    @discardableResult public func tzid(_ v: String) -> Self { property("TZID", v) }
    @discardableResult public func tzname(_ v: String) -> Self { text("TZNAME", v) }
    @discardableResult public func tzoffsetFrom(_ v: String) -> Self { property("TZOFFSETFROM", v) }
    @discardableResult public func tzoffsetTo(_ v: String) -> Self { property("TZOFFSETTO", v) }
    @discardableResult public func fbtype(_ v: String) -> Self { property("FBTYPE", v) }
    @discardableResult public func sequence(_ v: Int) -> Self { integer("SEQUENCE", v) }
    @discardableResult public func status(_ v: String) -> Self { property("STATUS", v) }
    @discardableResult public func priority(_ v: Int) -> Self { integer("PRIORITY", v) }
    @discardableResult public func classification(_ v: String) -> Self { property("CLASS", v) }
    @discardableResult public func categories(_ v: [String]) -> Self {
        component.items.append(.property(Property(name: "CATEGORIES", value: v.joined(separator: ","))))
        return self
    }
    @discardableResult public func url(_ v: String) -> Self { property("URL", v) }
    @discardableResult public func comment(_ v: String) -> Self { text("COMMENT", v) }
    @discardableResult public func relatedType(_ v: String) -> Self { property("RELATED-TYPE", v) }
    @discardableResult public func transp(_ v: String) -> Self { property("TRANSP", v) }
}

/// Builds a complete `VCALENDAR` object.
public final class CalendarBuilder {
    public var builder: ComponentBuilder

    public init() {
        self.builder = ComponentBuilder("VCALENDAR")
    }

    // MARK: - VCALENDAR-level properties

    @discardableResult public func version(_ v: String) -> Self { builder.version(v); return self }
    @discardableResult public func prodID(_ v: String) -> Self { builder.prodID(v); return self }
    @discardableResult public func calScale(_ v: String) -> Self { builder.calScale(v); return self }
    @discardableResult public func method(_ v: String) -> Self { builder.method(v); return self }

    // MARK: - Subcomponents

    @discardableResult public func event(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }
    @discardableResult public func todo(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }
    @discardableResult public func journal(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }
    @discardableResult public func timezone(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }
    @discardableResult public func freeBusy(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }
    @discardableResult public func subcomponent(_ b: ComponentBuilder) -> Self { builder.subcomponent(b); return self }

    /// The finished calendar.
    public var calendar: Calendar { Calendar(root: builder.component) }

    /// Serializes the built calendar to iCalendar text.
    public var serialized: String { calendar.serialized }
}
