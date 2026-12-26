// SPDX-License-Identifier: Apache-2.0

/// A number as the decimal text that the file stores.
///
/// The text never passes through `Double`, so no digit is lost here. The program that wrote the file may already have
/// lost some: Excel calculates with binary numbers and stores up to 17 digits, but shows 15. An entered `68.4` can be
/// stored as `68.400000000000006`. ``roundedTo15Digits()`` undoes that where the caller asks for it.
public struct XLSXNumber: Sendable, Hashable, CustomStringConvertible {
    /// The stored text, such as `1.50`, `-3` or `1E-5`.
    ///
    /// The format also allows spellings that JSON and other formats refuse: `+1`, `.5`, `5.` and `007`. They are kept.
    /// ``jsonText`` has none of them.
    public let text: String

    /// Nil unless `text` is a decimal number with an optional sign and exponent. Digits are needed on at least one side
    /// of the point, so `.5` and `5.` are numbers. White space, `NaN` and `INF` are not.
    public init?(_ text: String) {
        guard Decimal(text) != nil else { return nil }
        self.text = text
    }

    public var description: String { text }

    /// The same value, spelled as a JSON number: `+1` becomes `1`, `.5` becomes `0.5`, `5.` becomes `5` and `007`
    /// becomes `7`. All other digits stay, also the zeros in `1.50`, and so does the exponent.
    public var jsonText: String {
        guard var decimal = Decimal(text) else { return text }
        while decimal.pointIndex > 1, decimal.digits.first == 0 {
            decimal.digits.removeFirst()
            decimal.pointIndex -= 1
        }
        return decimal.text
    }

    /// The number with at most 15 significant digits, rounded half away from zero.
    ///
    /// A number that already has 15 digits or fewer keeps its text. Otherwise trailing zeros after the point are
    /// removed. This also changes whole numbers with more than 15 digits, which Excel cannot enter as numbers either.
    public func roundedTo15Digits() -> XLSXNumber {
        guard var decimal = Decimal(text), decimal.round(to: 15) else { return self }
        return XLSXNumber(decimal.text) ?? self
    }

    /// A decimal number, taken apart.
    struct Decimal {
        var isNegative = false
        /// The digits without the point, values 0 to 9.
        var digits: [UInt8] = []
        /// How many of the digits stand before the point.
        var pointIndex = 0
        /// The exponent as written, with its letter.
        var exponentText = ""
        /// Nil if the exponent is too large for any use.
        var exponent: Int? = 0

        init?(_ text: String) {
            var rest = text.utf8[...]
            if let sign = rest.first, sign == UInt8(ascii: "-") || sign == UInt8(ascii: "+") {
                isNegative = sign == UInt8(ascii: "-")
                rest.removeFirst()
            }
            func takeDigits() -> [UInt8] {
                let run = rest.prefix { (0x30...0x39).contains($0) }
                rest.removeFirst(run.count)
                return run.map { $0 - 0x30 }
            }
            digits = takeDigits()
            pointIndex = digits.count
            if rest.first == UInt8(ascii: ".") {
                rest.removeFirst()
                digits += takeDigits()
            }
            guard !digits.isEmpty else { return nil }
            if let letter = rest.first, letter == UInt8(ascii: "e") || letter == UInt8(ascii: "E") {
                exponentText = String(decoding: rest, as: UTF8.self)
                rest.removeFirst()
                let value = String(decoding: rest, as: UTF8.self)
                if let sign = rest.first, sign == UInt8(ascii: "-") || sign == UInt8(ascii: "+") { rest.removeFirst() }
                guard !rest.isEmpty, takeDigits().count > 0 else { return nil }
                exponent = Int(value)
            }
            guard rest.isEmpty else { return nil }
        }

        /// Returns false, and changes nothing, if there are no more than `count` significant digits.
        mutating func round(to count: Int) -> Bool {
            guard let first = digits.firstIndex(where: { $0 != 0 }), let last = digits.lastIndex(where: { $0 != 0 }),
                last - first + 1 > count
            else { return false }
            let cut = first + count
            let roundsUp = digits[cut] >= 5
            for index in cut..<digits.count { digits[index] = 0 }
            if roundsUp {
                var index = cut - 1
                while index >= 0, digits[index] == 9 {
                    digits[index] = 0
                    index -= 1
                }
                if index >= 0 {
                    digits[index] += 1
                } else {
                    digits.insert(1, at: 0)
                    pointIndex += 1
                }
            }
            while digits.count > pointIndex, digits.last == 0 { digits.removeLast() }
            return true
        }

        var text: String {
            func string(_ part: ArraySlice<UInt8>) -> String { String(decoding: part.map { $0 + 0x30 }, as: UTF8.self) }
            let whole = pointIndex == 0 ? "0" : string(digits[..<pointIndex])
            let fraction = pointIndex < digits.count ? "." + string(digits[pointIndex...]) : ""
            return (isNegative ? "-" : "") + whole + fraction + exponentText
        }
    }
}
