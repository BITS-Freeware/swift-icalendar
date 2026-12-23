/// The checks of one property: its name, its parameters, and its value.
extension CalendarCheck {
    mutating func checkProperty(_ property: ICalProperty, in component: String) {
        let name = ASCII.uppercased(property.name)
        if !ASCII.isName(name) || name == "BEGIN" || name == "END" {
            add(name, "\"\(name)\" is not a valid property name")
        }
        for parameter in property.parameters {
            if !ASCII.isName(parameter.name) { add(name, "\"\(parameter.name)\" is not a valid parameter name") }
            if parameter.values.isEmpty { add(name, "parameter \(parameter.name) has no value") }
        }
        if property.value.utf8.contains(where: ContentText.isControl) {
            add(name, "\(name) has a control character")
        }
        guard let type = PropertyType.of(name, in: component) else { return }
        if let problem = problem(property, name: name, type: type) { add(name, problem) }
        switch type {
        case .start, .starts: checkZone(property, name: name)
        case .timestamp: if property.tzid != nil { add(name, "\(name) is in UTC and can't have a TZID") }
        default: break
        }
    }

    /// The TZID of a date (RFC 5545 section 3.2.19).
    private mutating func checkZone(_ property: ICalProperty, name: String) {
        guard let tzid = property.tzid else { return }
        if property.date != nil {
            add(name, "a DATE can't have a TZID")
        } else if property.starts.contains(where: { $0.kind == .utc }) {
            add(name, "a time in UTC can't have a TZID")
        } else if tzid.utf8.first != UInt8(ascii: "/"), !zones.contains(tzid) {
            add(name, "there is no VTIMEZONE for the TZID \"\(tzid)\"")
        }
    }

    /// What is wrong with a value, or `nil`.
    private func problem(_ property: ICalProperty, name: String, type: PropertyType) -> String? {
        let value = property.value
        let isDate = property.parameterValue("VALUE").map { ASCII.sameName($0, "DATE") } ?? false
        func invalid(_ expected: String, unless isValid: Bool) -> String? {
            isValid ? nil : "\(name) must be \(expected), not \"\(value)\""
        }
        switch type {
        case .any:
            return nil
        case .text, .textList:
            return textProblem(value, name: name, isList: { if case .textList = type { return true } else { return false } }())
        case .timestamp:
            return invalid("a date-time in UTC", unless: property.dateTime?.kind == .utc)
        case .start:
            if !isDate, property.date != nil { return "\(name) is a DATE and must have VALUE=DATE" }
            return isDate ? invalid("a date", unless: property.date != nil)
                : invalid("a date-time", unless: property.dateTime != nil)
        case .starts:
            return startsProblem(property, name: name, isDate: isDate)
        case .duration:
            return invalid("a duration", unless: property.duration?.isStandard == true && value.utf8.first != UInt8(ascii: "-"))
        case .trigger:
            if let form = property.parameterValue("VALUE"), ASCII.sameName(form, "DATE-TIME") {
                return invalid("a date-time in UTC", unless: property.dateTime?.kind == .utc)
            }
            return invalid("a duration", unless: property.duration?.isStandard == true)
        case .periods:
            let periods = value.split(separator: ",", omittingEmptySubsequences: false).map { ICalPeriod.parse(String($0)) }
            return invalid("a list of periods in UTC", unless: periods.allSatisfy { isUTC($0) })
        case .recur:
            guard let rule = property.recur else { return "\(name) is not a recurrence rule: \"\(value)\"" }
            do { try rule.validate() } catch { return "\(name) is not valid: \(error)" }
            return nil
        case .offset:
            return invalid("a UTC offset", unless: ICalUTCOffset.parse(value).map { $0.seconds != 0 || value.hasPrefix("+") } ?? false)
        case .geo:
            let parts = value.split(separator: ";", omittingEmptySubsequences: false)
                .map { ICalValue.Float.parse(String($0))?.value }
            guard parts.count == 2, let latitude = parts[0], let longitude = parts[1] else {
                return invalid("a latitude and a longitude", unless: false)
            }
            return invalid("within the earth's coordinates", unless: abs(latitude) <= 90 && abs(longitude) <= 180)
        case .integer(let range):
            return invalid("a number from \(range.lowerBound) to \(range.upperBound)",
                           unless: ICalValue.Integer.parse(value).map { range.contains($0.value) } ?? false)
        case .oneOf(let values):
            return invalid(values.sorted().joined(separator: " or "), unless: values.contains(ASCII.uppercased(value)))
        }
    }

    private func isUTC(_ period: ICalPeriod?) -> Bool {
        guard let period, case .dateTime(let start) = period.start, start.kind == .utc else { return false }
        if case .dateTime(let end) = period.end { return end.kind == .utc && start < end }
        return true
    }

    private func startsProblem(_ property: ICalProperty, name: String, isDate: Bool) -> String? {
        let form = property.parameterValue("VALUE").map(ASCII.uppercased) ?? "DATE-TIME"
        let isValid: (String) -> Bool
        switch form {
        case "DATE": isValid = { ICalDate.parse($0) != nil }
        case "PERIOD" where name == "RDATE": isValid = { ICalPeriod.parse($0) != nil }
        case "DATE-TIME": isValid = { ICalDateTime.parse($0) != nil }
        default: return "\(name) can't have VALUE=\(form)"
        }
        let bad = property.value.split(separator: ",", omittingEmptySubsequences: false).map(String.init).first { !isValid($0) }
        return bad.map { "\(name) must be a list of \(form) values, and \"\($0)\" is not one" }
    }

    /// A backslash is only there to escape, and a comma or semicolon only
    /// with one (RFC 5545 section 3.3.11).
    private func textProblem(_ value: String, name: String, isList: Bool) -> String? {
        var isEscaped = false
        for byte in value.utf8 {
            switch byte {
            case UInt8(ascii: "\\"): isEscaped.toggle()
            case UInt8(ascii: ";"), UInt8(ascii: ","):
                if !isEscaped, !isList || byte == UInt8(ascii: ";") {
                    return "\(name) has a \"\(Unicode.Scalar(byte))\" without a backslash"
                }
                isEscaped = false
            default:
                if isEscaped, byte != UInt8(ascii: "n"), byte != UInt8(ascii: "N") {
                    return "\(name) has a backslash that escapes nothing"
                }
                isEscaped = false
            }
        }
        return isEscaped ? "\(name) ends in a backslash" : nil
    }
}
