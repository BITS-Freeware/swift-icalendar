/// Typed access to the value and the parameters of a property.
extension ICalProperty {
    /// The first parameter with a name, ignoring case.
    public func parameter(_ name: String) -> Parameter? {
        parameters.first { ASCII.sameName($0.name, name) }
    }

    /// The first value of the parameter with a name, ignoring case.
    public func parameterValue(_ name: String) -> String? {
        parameter(name)?.values.first
    }

    /// The `TZID` parameter: the time zone of a date-time without a `Z`.
    public var tzid: String? { parameterValue("TZID") }

    /// The value as TEXT, without its escapes.
    public var text: String { TextEscape.unescape(value) }

    /// The values of a list of TEXT, such as `CATEGORIES`, without their
    /// escapes. An escaped comma is part of a value.
    public var textList: [String] {
        TextEscape.split(value, at: ",").map(TextEscape.unescape)
    }

    /// The parts of a structured value, such as `GEO` or `REQUEST-STATUS`,
    /// without their escapes. An escaped semicolon is part of a value.
    public var textComponents: [String] {
        TextEscape.split(value, at: ";").map(TextEscape.unescape)
    }

    /// The value as a DATE, such as the start of an all-day event. `nil` for
    /// a DATE-TIME.
    public var date: ICalDate? { ICalDate.parse(value) }

    /// The value as a DATE-TIME. `nil` for a DATE.
    public var dateTime: ICalDateTime? { ICalDateTime.parse(value) }

    /// The value as a DURATION.
    public var duration: ICalDuration? { ICalDuration.parse(value) }

    /// The value as a recurrence rule.
    public var recur: Recur? { Recur.parse(value) }

    /// The starts in a list of DATE, DATE-TIME, or PERIOD values, as in
    /// `RDATE` and `EXDATE`. A DATE is its midnight. An invalid value is left
    /// out.
    public var starts: [ICalDateTime] {
        value.utf8.split(separator: UInt8(ascii: ",")).compactMap { item in
            let text = String(decoding: item, as: UTF8.self)
            if let dateTime = ICalDateTime.parse(text) { return dateTime }
            if let date = ICalDate.parse(text) { return ICalDateTime(startOf: date) }
            guard case .dateTime(let start)? = ICalPeriod.parse(text)?.start else { return nil }
            return start
        }
    }
}

extension ICalDateTime {
    /// Midnight at the start of a day, as a floating time.
    public init(startOf date: ICalDate) {
        self.init(date: date, time: ICalTime(hour: 0, minute: 0, second: 0), kind: .floating)
    }
}
