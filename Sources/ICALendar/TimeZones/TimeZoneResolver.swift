import Foundation

/// Resolves a TZID to a `ResolvedZone`.
public enum TimeZoneResolver {
    /// Resolves `tzid` using the calendar's own `VTIMEZONE` components first,
    /// then Foundation's `TimeZone`.
    ///
    /// This reads the `VTIMEZONE` every time. To resolve more than a few,
    /// make a `CalendarTimeZones` once.
    public static func resolve(_ tzid: String, in calendar: ICalCalendar) -> ResolvedZone? {
        let definition = calendar.root.components("VTIMEZONE").first { $0.property("TZID")?.text == tzid }
        if let definition { return zone(tzid, definition: definition) }
        return system(tzid)
    }

    static func zone(_ tzid: String, definition: ICalComponent) -> ResolvedZone {
        let table = ZoneTable(component: definition)
        return ResolvedZone(identifier: tzid, offsetAtSeconds: { table.offset(at: $0) })
    }

    /// The system's zone with a TZID. A TZID that begins with a `/` is a name
    /// from a registry, such as `/example.com/20260101/Europe/Berlin`; the
    /// zone it ends with is used.
    static func system(_ tzid: String) -> ResolvedZone? {
        if let zone = TimeZone(identifier: tzid) {
            return ResolvedZone(zone, identifier: tzid)
        }
        guard tzid.utf8.first == UInt8(ascii: "/") else { return nil }
        let parts = tzid.split(separator: "/")
        for count in [3, 2] where parts.count > count {
            let name = parts.suffix(count).joined(separator: "/")
            if let zone = TimeZone(identifier: name) { return ResolvedZone(zone, identifier: tzid) }
        }
        return nil
    }
}

/// The time zones of one calendar, each `VTIMEZONE` read once.
public struct CalendarTimeZones: Sendable {
    private var defined: [String: ResolvedZone] = [:]

    /// Reads the `VTIMEZONE` components of a calendar.
    public init(_ calendar: ICalCalendar) {
        for definition in calendar.root.components("VTIMEZONE") {
            guard let tzid = definition.property("TZID")?.text, defined[tzid] == nil else { continue }
            defined[tzid] = TimeZoneResolver.zone(tzid, definition: definition)
        }
    }

    /// The zone for a TZID: the calendar's own, or else the system's.
    public func zone(_ tzid: String) -> ResolvedZone? {
        defined[tzid] ?? TimeZoneResolver.system(tzid)
    }
}
