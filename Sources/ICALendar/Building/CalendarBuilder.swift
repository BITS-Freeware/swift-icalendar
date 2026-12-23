/// A fluent builder for iCalendar components and full calendars.
///
/// The builder wraps `ICalComponent` and offers typed helpers for the common
/// property/value combinations, so a calendar can be constructed in code
/// without hand-assembling `ICalProperty` values. The underlying `ICalComponent`
/// is still reachable via `component` for anything the helpers don't cover.
public final class ComponentBuilder {
    public var component: ICalComponent

    public init(_ name: String) {
        self.component = ICalComponent(name: name)
    }

    // MARK: - Generic property helpers

    /// Adds a plain property with a raw (already-escaped) value.
    @discardableResult
    public func property(_ name: String, _ value: String) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: value)))
        return self
    }

    /// Adds a TEXT property, escaping the raw text per RFC 5545 3.3.11.
    @discardableResult
    public func text(_ name: String, _ value: String) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: TextEscape.escape(value))))
        return self
    }

    /// Adds a DATE-TIME property, optionally in a named time zone. A time in
    /// UTC can't have one, and `tzid` is left out then.
    @discardableResult
    public func dateTime(_ name: String, _ value: ICalDateTime, tzid: String? = nil) -> Self {
        var params: [ICalProperty.Parameter] = []
        if let tzid, value.kind != .utc { params.append(ICalProperty.Parameter(name: "TZID", values: [tzid])) }
        component.items.append(.property(ICalProperty(name: name, parameters: params, value: value.description)))
        return self
    }

    /// Adds a DATE property, with the `VALUE=DATE` that says it is one.
    @discardableResult
    public func date(_ name: String, _ value: ICalDate) -> Self {
        dates(name, [value])
    }

    /// Adds a property with a list of dates, such as RDATE or EXDATE for an
    /// all-day event. An empty list adds nothing.
    @discardableResult
    public func dates(_ name: String, _ values: [ICalDate]) -> Self {
        guard !values.isEmpty else { return self }
        return property(name, parameter: ("VALUE", "DATE"), value: values.map(\.description).joined(separator: ","))
    }

    /// Adds a property with a list of date-times, such as RDATE or EXDATE,
    /// optionally in a named time zone. `tzid` is left out if any of them is
    /// in UTC. An empty list adds nothing.
    @discardableResult
    public func dateTimes(_ name: String, _ values: [ICalDateTime], tzid: String? = nil) -> Self {
        guard !values.isEmpty else { return self }
        let list = values.map(\.description).joined(separator: ",")
        guard let tzid, !values.contains(where: { $0.kind == .utc }) else { return property(name, list) }
        return property(name, parameter: ("TZID", tzid), value: list)
    }

    /// Adds a property with a list of TEXT values, such as CATEGORIES. A
    /// comma within a value is escaped.
    @discardableResult
    public func textList(_ name: String, _ values: [String]) -> Self {
        property(name, values.map(TextEscape.escape).joined(separator: ","))
    }

    /// Adds a DURATION property.
    @discardableResult
    public func duration(_ name: String, _ value: ICalDuration) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: value.description)))
        return self
    }

    /// Adds a recurrence rule (RRULE) property.
    @discardableResult
    public func recur(_ name: String, _ value: Recur) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: value.description)))
        return self
    }

    /// Adds a BOOLEAN property.
    @discardableResult
    public func boolean(_ name: String, _ value: Bool) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: ICalValue.Boolean(value).description)))
        return self
    }

    /// Adds an INTEGER property.
    @discardableResult
    public func integer(_ name: String, _ value: Int) -> Self {
        component.items.append(.property(ICalProperty(name: name, value: ICalValue.Integer(value).description)))
        return self
    }

    /// Adds a property with a single named parameter and a raw value.
    @discardableResult
    public func property(_ name: String, parameter: (String, String), value: String) -> Self {
        let p = ICalProperty.Parameter(name: parameter.0, values: [parameter.1])
        component.items.append(.property(ICalProperty(name: name, parameters: [p], value: value)))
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
    @discardableResult public func prodID(_ v: String) -> Self { text("PRODID", v) }
    @discardableResult public func calScale(_ v: String) -> Self { property("CALSCALE", v) }
    @discardableResult public func method(_ v: String) -> Self { property("METHOD", v) }
    @discardableResult public func uid(_ v: String) -> Self { text("UID", v) }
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
    @discardableResult public func rdate(_ v: [ICalDateTime], tzid: String? = nil) -> Self { dateTimes("RDATE", v, tzid: tzid) }
    @discardableResult public func rdate(_ v: [ICalDate]) -> Self { dates("RDATE", v) }
    @discardableResult public func exdate(_ v: [ICalDateTime], tzid: String? = nil) -> Self { dateTimes("EXDATE", v, tzid: tzid) }
    @discardableResult public func exdate(_ v: [ICalDate]) -> Self { dates("EXDATE", v) }
    @available(*, deprecated, message: "RDATE is a list of dates, not a rule: use rdate(_:tzid:)")
    @discardableResult public func rdate(_ v: Recur) -> Self { recur("RDATE", v) }
    @available(*, deprecated, message: "EXDATE is a list of dates, not a rule: use exdate(_:tzid:)")
    @discardableResult public func exdate(_ v: Recur) -> Self { recur("EXDATE", v) }
    @discardableResult public func recurrenceID(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("RECURRENCE-ID", v, tzid: tzid) }
    @discardableResult public func recurrenceID(_ v: ICalDate) -> Self { date("RECURRENCE-ID", v) }
    @discardableResult public func organizer(_ v: String) -> Self { property("ORGANIZER", v) }
    @discardableResult public func attendee(_ v: String, role: String = "REQ-PARTICIPANT", partStat: String? = nil) -> Self {
        var params: [ICalProperty.Parameter] = [ICalProperty.Parameter(name: "ROLE", values: [role])]
        if let partStat { params.append(ICalProperty.Parameter(name: "PARTSTAT", values: [partStat])) }
        component.items.append(.property(ICalProperty(name: "ATTENDEE", parameters: params, value: v)))
        return self
    }
    @discardableResult public func due(_ v: ICalDateTime, tzid: String? = nil) -> Self { dateTime("DUE", v, tzid: tzid) }
    @discardableResult public func due(_ v: ICalDate) -> Self { date("DUE", v) }
    @discardableResult public func completed(_ v: ICalDateTime) -> Self { dateTime("COMPLETED", v) }
    @discardableResult public func percentComplete(_ v: Int) -> Self { integer("PERCENT-COMPLETE", v) }
    @discardableResult public func action(_ v: String) -> Self { property("ACTION", v) }
    /// Adds TRIGGER, the time from the start of the event to the alarm.
    @discardableResult public func trigger(_ v: ICalDuration) -> Self { duration("TRIGGER", v) }
    @discardableResult public func trigger(_ v: String) -> Self { property("TRIGGER", v) }
    @discardableResult public func repeatCount(_ v: Int) -> Self { integer("REPEAT", v) }
    @discardableResult public func tzid(_ v: String) -> Self { text("TZID", v) }
    @discardableResult public func tzname(_ v: String) -> Self { text("TZNAME", v) }
    @discardableResult public func tzoffsetFrom(_ v: String) -> Self { property("TZOFFSETFROM", v) }
    @discardableResult public func tzoffsetTo(_ v: String) -> Self { property("TZOFFSETTO", v) }
    /// Adds FREEBUSY, the periods (in UTC) with a status such as `BUSY`.
    @discardableResult public func freeBusy(_ v: [ICalPeriod], type: String = "BUSY") -> Self {
        property("FREEBUSY", parameter: ("FBTYPE", type), value: v.map(\.description).joined(separator: ","))
    }
    @available(*, deprecated, message: "FBTYPE is a parameter of FREEBUSY: use freeBusy(_:type:)")
    @discardableResult public func fbtype(_ v: String) -> Self { property("FBTYPE", v) }
    @discardableResult public func sequence(_ v: Int) -> Self { integer("SEQUENCE", v) }
    @discardableResult public func status(_ v: String) -> Self { property("STATUS", v) }
    @discardableResult public func priority(_ v: Int) -> Self { integer("PRIORITY", v) }
    @discardableResult public func classification(_ v: String) -> Self { property("CLASS", v) }
    @discardableResult public func categories(_ v: [String]) -> Self { textList("CATEGORIES", v) }
    @discardableResult public func url(_ v: String) -> Self { property("URL", v) }
    @discardableResult public func comment(_ v: String) -> Self { text("COMMENT", v) }
    /// Adds RELATED-TO, the UID of another component. `type` is `PARENT`,
    /// `CHILD`, or `SIBLING`.
    @discardableResult public func relatedTo(_ v: String, type: String? = nil) -> Self {
        let value = TextEscape.escape(v)
        guard let type else { return property("RELATED-TO", value) }
        return property("RELATED-TO", parameter: ("RELTYPE", type), value: value)
    }
    @available(*, deprecated, message: "RELATED-TYPE is not an iCalendar property: use relatedTo(_:type:)")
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
    public var calendar: ICalCalendar { ICalCalendar(root: builder.component) }

    /// Serializes the built calendar to iCalendar text.
    public var serialized: String { calendar.serialized }
}
