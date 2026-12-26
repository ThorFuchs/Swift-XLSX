// SPDX-License-Identifier: Apache-2.0

/// Reads the cells of one worksheet.
struct SheetParser {
    let sharedStrings: [String]
    let formats: [NumberFormat]
    let limits: XLSXLimits
    /// The cells of all sheets read so far.
    var cellCount: Int
    private(set) var rows: [XLSXRow] = []
    private(set) var mergedRanges: [XLSXRange] = []

    init(sharedStrings: [String], formats: [NumberFormat], limits: XLSXLimits, cellCount: Int) {
        self.sharedStrings = sharedStrings
        self.formats = formats
        self.limits = limits
        self.cellCount = cellCount
    }

    mutating func parse(_ scanner: inout PartScanner) throws(XLSXError) {
        try scanner.root("worksheet", in: Spreadsheet.main)
        var sawData = false
        while let element = try scanner.child() {
            switch element.local {
            case "sheetData" where Spreadsheet.isMain(element):
                guard !sawData else { throw scanner.invalid("the sheet has its data twice") }
                sawData = true
                while let row = try scanner.child() {
                    guard Spreadsheet.isMain(row), row.local == "row" else {
                        throw scanner.error(.unsupported, "unexpected element \(row.local) between rows")
                    }
                    try readRow(&scanner)
                }
            case "mergeCells" where Spreadsheet.isMain(element):
                while let item = try scanner.child() {
                    guard let range = XLSXRange(try scanner.required("ref")) else {
                        throw scanner.invalid("a merged range is not valid")
                    }
                    if Spreadsheet.isMain(item), item.local == "mergeCell" { mergedRanges.append(range) }
                    try scanner.skip()
                }
            default: try scanner.skip()
            }
        }
        try scanner.finish()
        guard sawData else { throw scanner.invalid("the sheet has no data element") }
    }

    private mutating func readRow(_ scanner: inout PartScanner) throws(XLSXError) {
        if rows.count.isMultiple(of: 256), Task.isCancelled { throw XLSXError(.cancelled, "reading was cancelled") }
        guard rows.count < limits.maxRowsPerSheet else {
            throw scanner.error(.limitExceeded, "the sheet has more than \(limits.maxRowsPerSheet) rows")
        }
        let previous = rows.last?.number ?? 0
        let number = try scanner.integer("r") ?? previous + 1
        guard number > previous, number <= XLSXCellReference.maxRow else {
            throw scanner.invalid("the rows are not in ascending order or outside the sheet")
        }
        let isHidden = try scanner.boolean("hidden") ?? false
        var cells: [XLSXCell] = []
        while let element = try scanner.child() {
            guard Spreadsheet.isMain(element), element.local == "c" else {
                if Spreadsheet.isMain(element), element.local == "extLst" {
                    try scanner.skip()
                    continue
                }
                throw scanner.error(.unsupported, "unexpected element \(element.local) in a row")
            }
            guard cellCount < limits.maxCells else {
                throw scanner.error(.limitExceeded, "the workbook has more than \(limits.maxCells) cells")
            }
            cellCount += 1
            let column = cells.last?.reference.column ?? 0
            let stated = scanner.attribute("r")
            guard
                let reference = stated.map({ XLSXCellReference($0) })
                    ?? XLSXCellReference(row: number, column: column + 1),
                reference.row == number, reference.column > column
            else { throw scanner.invalid("the cells of row \(number) are not in ascending order or in another row") }
            scanner.cell = reference
            cells.append(XLSXCell(reference: reference, value: try readValue(&scanner)))
            scanner.cell = nil
        }
        rows.append(XLSXRow(number: number, isHidden: isHidden, cells: cells))
    }

    private func readValue(_ scanner: inout PartScanner) throws(XLSXError) -> XLSXValue {
        let type = scanner.attribute("t") ?? "n"
        let style = try scanner.integer("s") ?? 0
        guard formats.indices.contains(style) else { throw scanner.invalid("the cell has a style that does not exist") }

        var stored: String?
        var inline: String?
        var expression: String?
        var hasFormula = false
        while let element = try scanner.child() {
            guard Spreadsheet.isMain(element) else {
                throw scanner.error(.unsupported, "unexpected element \(element.local) in a cell")
            }
            switch element.local {
            case "v" where stored == nil: stored = try scanner.text()
            case "is" where inline == nil: inline = try RichText.read(&scanner, limits: limits)
            case "f" where !hasFormula:
                hasFormula = true
                let text = try scanner.text()
                expression = text.isEmpty ? nil : text
            case "extLst": try scanner.skip()
            default: throw scanner.invalid("unexpected element \(element.local) in a cell")
            }
        }
        guard stored == nil || inline == nil else { throw scanner.invalid("the cell has two values") }

        // Some programs write an empty element for a formula they have not calculated.
        let hasNoResult = hasFormula && type != "str" && stored?.isEmpty == true
        var value: XLSXValue?
        if let inline {
            guard type == "inlineStr" else { throw scanner.invalid("the cell has an inline text but another type") }
            value = .text(inline)
        } else if let stored, !hasNoResult {
            value = try convert(stored, type: type, format: formats[style], scanner)
        }
        return hasFormula ? .formula(XLSXFormula(expression: expression, cachedValue: value)) : value ?? .empty
    }

    private func convert(
        _ text: String, type: String, format: NumberFormat, _ scanner: PartScanner
    ) throws(XLSXError) -> XLSXValue {
        switch type {
        case "n":
            guard let number = XLSXNumber(text) else {
                throw scanner.error(.invalidValue, "the cell has no valid number")
            }
            switch format {
            case .number: return .number(number)
            case .date(let kind): return .date(XLSXDate(.serial(number, kind)))
            case .unclear:
                throw scanner.error(.unsupported, "the number format does not say whether the cell is a date")
            }
        case "s":
            guard text.utf8.allSatisfy({ (0x30...0x39).contains($0) }), let index = Int(text),
                sharedStrings.indices.contains(index)
            else { throw scanner.error(.invalidValue, "the cell refers to a text that does not exist") }
            return .text(sharedStrings[index])
        case "str": return .text(try RichText.unescape(text, scanner))
        case "b":
            switch text {
            case "1", "true": return .boolean(true)
            case "0", "false": return .boolean(false)
            default: throw scanner.error(.invalidValue, "the cell has no valid boolean")
            }
        case "e":
            guard text.hasPrefix("#") else { throw scanner.error(.invalidValue, "the cell has no valid error") }
            return .error(text)
        case "d":
            guard !text.isEmpty else { throw scanner.error(.invalidValue, "the cell has no valid date") }
            return .date(XLSXDate(.iso8601(text)))
        default: throw scanner.error(.unsupported, "the cell has the unknown type \(type.prefix(20))")
        }
    }
}
