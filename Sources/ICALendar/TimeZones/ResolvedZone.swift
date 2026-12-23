import Foundation

/// A resolved time zone: knows the UTC offset at any instant and can turn a
/// local wall-clock date-time into a UTC instant, handling DST gaps and
/// overlaps per RFC 5545.
public struct ResolvedZone: Sendable {
    /// The UTC offset (seconds) in effect at the given UTC instant.
    public let offsetAt: @Sendable (Date) -> Int
    /// The identifier this zone was resolved from.
    public let identifier: String
    /// `offsetAt`, by whole seconds since 1970.
    private let offsetAtSeconds: @Sendable (Int) -> Int

    init(identifier: String, offsetAtSeconds: @escaping @Sendable (Int) -> Int) {
        self.identifier = identifier
        self.offsetAtSeconds = offsetAtSeconds
        offsetAt = { offsetAtSeconds(Self.wholeSeconds($0)) }
    }

    /// A zone with its own rules: `offsetAt` is the UTC offset in seconds at
    /// a UTC instant.
    public init(identifier: String, offsetAt: @escaping @Sendable (Date) -> Int) {
        self.identifier = identifier
        self.offsetAt = offsetAt
        offsetAtSeconds = { offsetAt(Date(timeIntervalSince1970: TimeInterval($0))) }
    }

    /// The rules of a Foundation time zone. The `identifier` is the zone's
    /// own unless another is given.
    public init(_ timeZone: TimeZone, identifier: String? = nil) {
        self.init(identifier: identifier ?? timeZone.identifier) { (date: Date) in timeZone.secondsFromGMT(for: date) }
    }

    /// A zone that is always the same number of seconds ahead of UTC.
    init(identifier: String, fixedOffset: Int) {
        self.init(identifier: identifier, offsetAtSeconds: { _ in fixedOffset })
    }

    /// Coordinated Universal Time.
    public static let utc = ResolvedZone(identifier: "UTC", fixedOffset: 0)

    public func offset(atUTC date: Date) -> Int { offsetAt(date) }

    /// Converts a UTC instant to the zone's local wall-clock date-time.
    public func local(fromUTC utc: Date) -> ICalDateTime {
        local(utcSeconds: Self.wholeSeconds(utc))
    }

    func local(utcSeconds: Int) -> ICalDateTime {
        ICalDateTime(wallSeconds: utcSeconds + offsetAtSeconds(utcSeconds), kind: .floating)
    }

    /// Whether a local wall-clock date-time actually exists in this zone.
    ///
    /// Returns false for times inside a DST gap (spring forward), where the
    /// wall clock jumps ahead and the time never occurs.
    public func existsLocal(_ local: ICalDateTime) -> Bool {
        instant(of: local.wallSeconds).exists
    }

    /// Converts a local wall-clock date-time to a UTC instant (RFC 5545
    /// section 3.3.5).
    ///
    /// - Gap (spring forward): the local time does not exist; the offset
    ///   before the gap is used, which moves it forward by the gap's length.
    /// - Overlap (fall back): the local time occurs twice; the first
    ///   occurrence is chosen.
    public func utc(fromLocal local: ICalDateTime) -> Date {
        Date(timeIntervalSince1970: TimeInterval(utcSeconds(local)))
    }

    func utcSeconds(_ local: ICalDateTime) -> Int { instant(of: local.wallSeconds).seconds }

    /// The first instant at which the zone's clock shows `wall`. If there is
    /// none, the one that the offset from before the gap gives.
    private func instant(of wall: Int) -> (seconds: Int, exists: Bool) {
        // An offset is less than a day, so these two are in effect before and
        // after any change that `wall` can be near.
        let before = offsetAtSeconds(wall - 86_400)
        if offsetAtSeconds(wall - before) == before { return (wall - before, true) }
        let after = offsetAtSeconds(wall + 86_400)
        if offsetAtSeconds(wall - after) == after { return (wall - after, true) }
        // Only a zone with two changes within two days gets here with a time
        // that exists: the offset between them is the one left to try.
        let between = offsetAtSeconds(wall - before)
        if offsetAtSeconds(wall - between) == between { return (wall - between, true) }
        return (wall - before, false)
    }

    /// The seconds since 1970, rounded down. A date too far away for a
    /// calendar with four-digit years is moved to the nearest one that isn't.
    private static func wholeSeconds(_ date: Date) -> Int {
        let seconds = date.timeIntervalSince1970
        guard !seconds.isNaN else { return 0 }
        return Int(min(max(seconds.rounded(.down), -1e12), 1e12))
    }
}
