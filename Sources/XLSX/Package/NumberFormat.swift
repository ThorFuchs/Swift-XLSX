// SPDX-License-Identifier: Apache-2.0

/// What a number format makes of a number.
enum NumberFormat: Hashable {
    case number
    case date(XLSXDate.Kind)
    /// The format does not say reliably whether the number is a date.
    case unclear

    /// The formats that a file uses by number, without defining them.
    init(builtIn id: Int) {
        switch id {
        case 0...13, 37...44, 48, 49: self = .number
        case 14...17: self = .date(.date)
        case 18...21, 45, 47: self = .date(.time)
        case 22: self = .date(.dateTime)
        case 46: self = .date(.duration)
        // East Asian formats. These have the same meaning in every language of Excel; 34, 35, 55 and 56 do not.
        case 27...31, 36, 50...54, 57, 58: self = .date(.date)
        case 32, 33: self = .date(.time)
        default: self = .unclear
        }
    }

    /// Reads a format code such as `yyyy\-mm\-dd;@` or `#,##0.00 "days"`.
    init(code: String) {
        // Sections apply to positive, negative and zero values. Dates are positive, so the first one decides.
        let sections = Self.sections(of: code)
        let first = Self.classify(sections[0])
        if first == .number, sections.dropFirst().contains(where: { Self.classify($0) != .number }) {
            self = .unclear
        } else {
            self = first
        }
    }

    private enum Token: Hashable {
        case letter(Character)
        case elapsed
        case other
    }

    /// The meaningful characters of each section. Quoted and escaped text, colors and locales are left out.
    private static func sections(of code: String) -> [[Token]] {
        var sections: [[Token]] = [[]]
        var rest = Array(code)[...]
        while let character = rest.popFirst() {
            switch character {
            case ";": sections.append([])
            case "\"":
                while let next = rest.popFirst(), next != "\"" {}
            case "\\", "_", "*": _ = rest.popFirst()
            case "[":
                var content = ""
                while let next = rest.popFirst(), next != "]" { content.append(next) }
                if let letter = content.lowercased().first, "hms".contains(letter),
                    content.lowercased().allSatisfy({ $0 == letter })
                {
                    sections[sections.count - 1].append(.elapsed)
                }
            default:
                let lower = Character(character.lowercased())
                // `E+` and `E-` belong to a scientific number, a plain `e` is a year.
                if lower == "e", rest.first == "+" || rest.first == "-" {
                    rest.removeFirst()
                    sections[sections.count - 1].append(.other)
                } else {
                    sections[sections.count - 1].append(lower.isLetter ? .letter(lower) : .other)
                }
            }
        }
        return sections
    }

    private static func classify(_ tokens: [Token]) -> NumberFormat {
        let letters = tokens.map { token -> Character in
            if case .letter(let letter) = token { letter } else { " " }
        }
        let word = String(letters)
        if word.contains("general") { return .number }
        if tokens.contains(.elapsed) { return .date(.duration) }
        let hasTime = word.contains("h") || word.contains("s") || word.contains("am p") || word.contains("a p")
        // `m` is a month, or minutes beside hours or seconds. Three or more are always a month.
        let hasMonth = word.contains("mmm") || (word.contains("m") && !hasTime)
        let hasDate = hasMonth || word.contains { "ydegb".contains($0) }
        switch (hasDate, hasTime) {
        case (true, true): return .date(.dateTime)
        case (true, false): return .date(.date)
        case (false, true): return .date(.time)
        case (false, false): return .number
        }
    }
}
