// SPDX-License-Identifier: Apache-2.0

/// The first day of the serial numbers that stand for dates. It is a setting of the whole workbook.
public enum XLSXDateSystem: Sendable, Hashable {
    /// 1 is 1 January 1900. The system also has a 29 February 1900, which never existed.
    case from1900
    /// 0 is 1 January 1904.
    case from1904
}

/// The content of a date cell.
public struct XLSXDate: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// The format shows a date without a time.
        case date
        /// The format shows a time without a date.
        case time
        case dateTime
        /// The format shows hours, minutes or seconds that count on past a day, such as `[h]:mm`.
        case duration
    }

    public enum Storage: Sendable, Hashable {
        /// Days since the start of the date system, and what the number format shows of it.
        case serial(XLSXNumber, Kind)
        /// An ISO 8601 text, as some programs store it.
        case iso8601(String)
    }

    public let storage: Storage

    public init(_ storage: Storage) { self.storage = storage }

    /// The value as ISO 8601 text without a time zone, because a workbook has none.
    ///
    /// The result is `2026-12-26`, `2026-12-26T14:30:00`, `14:30:00` or, for a duration, `PT36H30M`. Times are rounded
    /// to a millisecond, since a serial number cannot store most times exactly. If the number holds more than its
    /// format shows, for example a time behind a date, the result has both.
    ///
    /// Nil for a serial number that is no date: a negative one, one after the year 9999, or 29 February 1900.
    public func iso8601(in system: XLSXDateSystem) -> String? {
        switch storage {
        case .iso8601(let text): return text
        case .serial(let number, let kind):
            guard let (day, milliseconds) = Self.split(number) else { return nil }
            if kind == .duration { return Self.duration(days: day, milliseconds: milliseconds) }
            // A time without a date is less than a day.
            if kind == .time, day == 0 { return Self.time(milliseconds) }
            guard let date = Self.date(day, in: system) else { return nil }
            return kind == .date && milliseconds == 0 ? date : "\(date)T\(Self.time(milliseconds))"
        }
    }

    private static let millisecondsPerDay = 86_400_000
    /// 31 December 9999 in the 1900 system.
    private static let maxDay = 2_958_465

    /// Whole days and the rest in milliseconds, in exact decimal arithmetic.
    private static func split(_ number: XLSXNumber) -> (day: Int, milliseconds: Int)? {
        guard let decimal = XLSXNumber.Decimal(number.text), let exponent = decimal.exponent else { return nil }
        guard decimal.digits.contains(where: { $0 != 0 }) else { return (0, 0) }
        guard !decimal.isNegative, abs(exponent) <= 400 else { return nil }
        let point = decimal.pointIndex + exponent
        var day = 0
        var index = 0
        while index < point {
            day = day * 10 + (index < decimal.digits.count ? Int(decimal.digits[index]) : 0)
            guard day <= maxDay else { return nil }
            index += 1
        }
        // 18 digits of the fraction are far below a millisecond and fit into 64 bits.
        var fraction: Int128 = 0
        for offset in 0..<18 {
            let index = point + offset
            fraction = fraction * 10 + (decimal.digits.indices.contains(index) ? Int128(decimal.digits[index]) : 0)
        }
        let unit: Int128 = 1_000_000_000_000_000_000
        let milliseconds = Int((fraction * Int128(millisecondsPerDay) + unit / 2) / unit)
        return milliseconds == millisecondsPerDay ? (day + 1, 0) : (day, milliseconds)
    }

    private static func date(_ day: Int, in system: XLSXDateSystem) -> String? {
        // Days since 1 January 1970.
        let epochDay: Int
        switch system {
        case .from1904: epochDay = day - 24_107
        case .from1900:
            guard day >= 1, day != 60 else { return nil }
            epochDay = day - (day < 60 ? 25_568 : 25_569)
        }
        // Civil date from days, after Howard Hinnant's `civil_from_days`. All values here are positive.
        let shifted = epochDay + 719_468
        let era = shifted / 146_097
        let dayOfEra = shifted % 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let dayOfMonth = dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        guard year <= 9999 else { return nil }
        return "\(year)-\(pad(month))-\(pad(dayOfMonth))"
    }

    private static func time(_ milliseconds: Int) -> String {
        let seconds = milliseconds / 1_000
        let text = "\(pad(seconds / 3_600)):\(pad(seconds / 60 % 60)):\(pad(seconds % 60))"
        return text + fraction(milliseconds % 1_000)
    }

    private static func duration(days: Int, milliseconds: Int) -> String {
        let seconds = milliseconds / 1_000
        let hours = days * 24 + seconds / 3_600
        let minutes = seconds / 60 % 60
        let rest = seconds % 60
        var text = "PT"
        if hours > 0 { text += "\(hours)H" }
        if minutes > 0 { text += "\(minutes)M" }
        if rest > 0 || milliseconds % 1_000 > 0 || text == "PT" { text += "\(rest)\(fraction(milliseconds % 1_000))S" }
        return text
    }

    private static func fraction(_ milliseconds: Int) -> String {
        milliseconds == 0 ? "" : "." + pad(milliseconds, to: 3)
    }

    private static func pad(_ value: Int, to width: Int = 2) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }
}
