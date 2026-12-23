/// An event, to-do, or journal entry with all of its occurrences.
///
/// A calendar has a repeating event as one component with the rule and
/// another for each occurrence that was changed, all with the same `UID`.
/// `ICalCalendar.recurringComponents(_:)` puts them together.
public struct RecurringComponent: Sendable {
    /// The component that repeats, or stands alone.
    public let component: ICalComponent
    /// The components that change one occurrence each, in calendar order.
    public let overrides: [ICalComponent]
    /// When it takes place.
    public let recurrence: RecurrenceSet

    /// The component that describes an occurrence: the one that changed it,
    /// or else `component`.
    public func component(for occurrence: Occurrence) -> ICalComponent {
        changed[occurrence.local].map { overrides[$0] } ?? component
    }

    /// The places in `overrides` by their new start.
    private let changed: [ICalDateTime: Int]

    fileprivate init?(_ component: ICalComponent, overrides: [ICalComponent], zones: CalendarTimeZones) {
        guard let reader = StartReader(component, zones: zones) else { return nil }
        var moves: [RecurrenceOverride] = []
        var removed: [ICalDateTime] = []
        var changed: [ICalDateTime: Int] = [:]
        for (index, override) in overrides.enumerated() {
            guard let id = override.property("RECURRENCE-ID").flatMap({ reader.starts($0).first }) else { continue }
            if let status = override.property("STATUS")?.value, ASCII.sameName(status, "CANCELLED") {
                removed.append(id)
                continue
            }
            let start = override.property("DTSTART").flatMap { reader.starts($0).first } ?? id
            moves.append(RecurrenceOverride(id: id, dtstart: start))
            changed[normalizeLocal(start, zone: reader.zone)] = index
        }
        self.component = component
        self.overrides = overrides
        self.changed = changed
        recurrence = reader.recurrence(of: component, removed: removed, overrides: moves)
    }

    fileprivate static func all(_ name: String, in calendar: ICalCalendar) -> [RecurringComponent] {
        let zones = CalendarTimeZones(calendar)
        let components = calendar.root.components(name)
        /// The place in `components` of the one that repeats, by UID.
        var mains: [String: Int] = [:]
        for (index, component) in components.enumerated() where component.property("RECURRENCE-ID") == nil {
            if let uid = component.property("UID")?.text, mains[uid] == nil { mains[uid] = index }
        }
        var overrides: [Int: [ICalComponent]] = [:]
        var order: [Int] = []
        for (index, component) in components.enumerated() {
            if component.property("RECURRENCE-ID") != nil, let main = component.property("UID").flatMap({ mains[$0.text] }) {
                overrides[main, default: []].append(component)
            } else {
                order.append(index)
            }
        }
        return order.compactMap { RecurringComponent(components[$0], overrides: overrides[$0] ?? [], zones: zones) }
    }
}

extension ICalCalendar {
    /// The components with a name (`VEVENT`, `VTODO`, or `VJOURNAL`), each
    /// with its occurrences: RRULE, RDATE, EXDATE, the components that change
    /// or cancel one occurrence, and the time zones they are in.
    ///
    /// A component without a valid DTSTART is left out. An occurrence that
    /// was changed, but whose event isn't in the calendar, stands alone.
    /// `RANGE=THISANDFUTURE` is read as a change of the one occurrence.
    public func recurringComponents(_ name: String = "VEVENT") -> [RecurringComponent] {
        RecurringComponent.all(name, in: self)
    }
}

extension RecurrenceSet {
    /// The occurrences of one component: its DTSTART, RRULE, RDATE, and
    /// EXDATE. `nil` without a valid DTSTART.
    ///
    /// An all-day DTSTART (a DATE) is a floating midnight. A TZID that
    /// `zones` doesn't know is taken for floating time. For a calendar with
    /// changed occurrences, see `ICalCalendar.recurringComponents(_:)`.
    public init?(_ component: ICalComponent, zones: CalendarTimeZones) {
        guard let reader = StartReader(component, zones: zones) else { return nil }
        self = reader.recurrence(of: component, removed: [], overrides: [])
    }
}

/// Reads the dates of a component on the clock of its DTSTART.
private struct StartReader {
    let start: ICalDateTime
    let zone: ResolvedZone?
    private let tzid: String?
    private let zones: CalendarTimeZones

    init?(_ component: ICalComponent, zones: CalendarTimeZones) {
        guard let property = component.property("DTSTART"), let start = property.starts.first else { return nil }
        self.start = start
        self.zones = zones
        tzid = start.kind == .utc || property.date != nil ? nil : property.tzid
        zone = tzid.flatMap(zones.zone)
    }

    /// The dates of a property. One in another zone than DTSTART's is turned
    /// into UTC.
    func starts(_ property: ICalProperty) -> [ICalDateTime] {
        guard let other = property.tzid, other != tzid, zone != nil || start.kind == .utc,
              let otherZone = zones.zone(other) else { return property.starts }
        return property.starts.map {
            $0.kind == .utc ? $0 : ICalDateTime(wallSeconds: otherZone.utcSeconds($0), kind: .utc)
        }
    }

    func recurrence(of component: ICalComponent, removed: [ICalDateTime],
                    overrides: [RecurrenceOverride]) -> RecurrenceSet {
        RecurrenceSet(dtstart: start, rule: component.property("RRULE")?.recur, zone: zone,
                      rdates: component.properties("RDATE").flatMap(starts),
                      exdates: component.properties("EXDATE").flatMap(starts) + removed, overrides: overrides)
    }
}
