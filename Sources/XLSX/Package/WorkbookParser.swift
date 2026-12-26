// SPDX-License-Identifier: Apache-2.0

/// Namespaces of ordinary and of strict files.
enum Spreadsheet {
    static let main = [
        "http://schemas.openxmlformats.org/spreadsheetml/2006/main", "http://purl.oclc.org/ooxml/spreadsheetml/main",
    ]
    static let relationships = [
        "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
        "http://purl.oclc.org/ooxml/officeDocument/relationships",
    ]
    static let workbookType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"

    static func isMain(_ name: XMLScanner.Name) -> Bool { main.contains(name.namespace) }
}

struct WorkbookParser {
    private struct SheetEntry {
        let name: String
        let visibility: XLSXSheet.Visibility
        let relationship: String
    }

    let package: OPCPackage
    let limits: XLSXLimits

    func parse() throws(XLSXError) -> XLSXWorkbook {
        let candidates = try package.relationships(of: "").values.filter { $0.type == "officeDocument" }
        guard candidates.count == 1, let part = candidates[0].part else {
            throw XLSXError(.notAWorkbook, "the archive has no main document")
        }
        guard package.contentType(of: part) == Spreadsheet.workbookType else {
            throw XLSXError(.notAWorkbook, "the main document is not an .xlsx workbook", part: part)
        }

        var entries: [SheetEntry] = []
        var names: [(name: String, sheet: Int?, expression: String)] = []
        var dateSystem = XLSXDateSystem.from1900
        var scanner = try package.scanner(for: part)
        try scanner.root("workbook", in: Spreadsheet.main)
        while let element = try scanner.child() {
            switch element.local {
            case "workbookPr" where Spreadsheet.isMain(element):
                if try scanner.boolean("date1904") == true { dateSystem = .from1904 }
                try scanner.skip()
            case "sheets" where Spreadsheet.isMain(element):
                while let sheet = try scanner.child() {
                    guard Spreadsheet.isMain(sheet), sheet.local == "sheet" else {
                        throw scanner.invalid("unexpected element \(sheet.local)")
                    }
                    guard entries.count < limits.maxSheets else {
                        throw scanner.error(.limitExceeded, "the workbook has more than \(limits.maxSheets) sheets")
                    }
                    let name = try scanner.required("name")
                    guard let visibility = XLSXSheet.Visibility(rawValue: scanner.attribute("state") ?? "visible")
                    else {
                        throw scanner.invalid("a sheet has an unknown state")
                    }
                    guard let id = Spreadsheet.relationships.lazy.compactMap({ scanner.attribute("id", in: $0) }).first
                    else { throw scanner.invalid("a sheet has no relationship") }
                    guard !entries.contains(where: { $0.name.lowercased() == name.lowercased() }) else {
                        throw scanner.invalid("two sheets have the same name")
                    }
                    entries.append(SheetEntry(name: name, visibility: visibility, relationship: id))
                    try scanner.skip()
                }
            case "definedNames" where Spreadsheet.isMain(element):
                while let item = try scanner.child() {
                    guard Spreadsheet.isMain(item), item.local == "definedName" else {
                        throw scanner.invalid("unexpected element \(item.local)")
                    }
                    let name = try scanner.required("name")
                    let sheet = try scanner.integer("localSheetId")
                    names.append((name, sheet, try scanner.text()))
                }
            default: try scanner.skip()
            }
        }
        try scanner.finish()
        guard !entries.isEmpty else { throw XLSXError(.invalidStructure, "the workbook has no sheets", part: part) }

        var definedNames: [XLSXDefinedName] = []
        for name in names {
            if let sheet = name.sheet, !entries.indices.contains(sheet) {
                throw XLSXError(.invalidStructure, "a defined name belongs to a sheet that does not exist", part: part)
            }
            definedNames.append(
                XLSXDefinedName(
                    name: name.name, sheet: name.sheet.map { entries[$0].name }, expression: name.expression))
        }

        let relationships = try package.relationships(of: part)
        func single(_ type: String) throws(XLSXError) -> String? {
            let parts = relationships.values.filter { $0.type == type }
            guard parts.count <= 1 else {
                throw XLSXError(.invalidStructure, "the workbook has more than one part for \(type)", part: part)
            }
            return parts.first?.part
        }
        let texts = try single("sharedStrings").map { part throws(XLSXError) in try sharedStrings(part) } ?? []
        let formats = try single("styles").map { part throws(XLSXError) in try numberFormats(part) } ?? [.number]

        var sheets: [XLSXSheet] = []
        var otherSheets: [String] = []
        var cellCount = 0
        for entry in entries {
            guard let relationship = relationships[entry.relationship] else {
                throw XLSXError(.invalidStructure, "a sheet has no part", part: part, sheet: entry.name)
            }
            guard relationship.type == "worksheet" else {
                otherSheets.append(entry.name)
                continue
            }
            guard let sheetPart = relationship.part else {
                throw XLSXError(.unsupported, "a sheet is stored in another file", part: part, sheet: entry.name)
            }
            var parser = SheetParser(sharedStrings: texts, formats: formats, limits: limits, cellCount: cellCount)
            var scanner = try package.scanner(for: sheetPart)
            scanner.sheet = entry.name
            try parser.parse(&scanner)
            cellCount = parser.cellCount
            sheets.append(
                XLSXSheet(
                    name: entry.name, visibility: entry.visibility, rows: parser.rows,
                    mergedRanges: parser.mergedRanges, tables: try tables(of: sheetPart, sheet: entry.name)))
        }
        return XLSXWorkbook(
            sheets: sheets, otherSheets: otherSheets, definedNames: definedNames, dateSystem: dateSystem)
    }

    private func sharedStrings(_ part: String) throws(XLSXError) -> [String] {
        var scanner = try package.scanner(for: part)
        try scanner.root("sst", in: Spreadsheet.main)
        var result: [String] = []
        while let element = try scanner.child() {
            guard Spreadsheet.isMain(element) else {
                try scanner.skip()
                continue
            }
            switch element.local {
            case "si":
                if result.count.isMultiple(of: 1_024), Task.isCancelled {
                    throw XLSXError(.cancelled, "reading was cancelled")
                }
                result.append(try RichText.read(&scanner, limits: limits))
            case "extLst": try scanner.skip()
            default: throw scanner.invalid("unexpected element \(element.local)")
            }
        }
        try scanner.finish()
        return result
    }

    /// The meaning of the number format of each cell style.
    private func numberFormats(_ part: String) throws(XLSXError) -> [NumberFormat] {
        var scanner = try package.scanner(for: part)
        try scanner.root("styleSheet", in: Spreadsheet.main)
        var custom: [Int: NumberFormat] = [:]
        var styles: [Int] = []
        while let element = try scanner.child() {
            switch element.local {
            case "numFmts" where Spreadsheet.isMain(element):
                while let format = try scanner.child() {
                    if Spreadsheet.isMain(format), format.local == "numFmt", let id = try scanner.integer("numFmtId") {
                        custom[id] = NumberFormat(code: try scanner.required("formatCode"))
                    }
                    try scanner.skip()
                }
            case "cellXfs" where Spreadsheet.isMain(element):
                while let style = try scanner.child() {
                    guard Spreadsheet.isMain(style), style.local == "xf" else {
                        throw scanner.invalid("unexpected element \(style.local)")
                    }
                    styles.append(try scanner.integer("numFmtId") ?? 0)
                    try scanner.skip()
                }
            default: try scanner.skip()
            }
        }
        try scanner.finish()
        return styles.isEmpty ? [.number] : styles.map { custom[$0] ?? NumberFormat(builtIn: $0) }
    }

    private func tables(of sheetPart: String, sheet: String) throws(XLSXError) -> [XLSXTable] {
        var result: [XLSXTable] = []
        let relationships = try package.relationships(of: sheetPart).filter { $0.value.type == "table" }
        for (_, relationship) in relationships {
            guard let part = relationship.part else { continue }
            var scanner = try package.scanner(for: part)
            scanner.sheet = sheet
            try scanner.root("table", in: Spreadsheet.main)
            let name = try scanner.required("displayName")
            guard let range = XLSXRange(try scanner.required("ref")) else {
                throw scanner.invalid("a table has no valid range")
            }
            let header = try scanner.integer("headerRowCount") ?? 1
            let totals = try scanner.integer("totalsRowCount") ?? 0
            guard header <= 1, header + totals <= range.last.row - range.first.row + 1 else {
                throw scanner.invalid("a table has more header or totals rows than it can have")
            }
            var columns: [String] = []
            while let element = try scanner.child() {
                guard Spreadsheet.isMain(element), element.local == "tableColumns" else {
                    try scanner.skip()
                    continue
                }
                while let column = try scanner.child() {
                    if Spreadsheet.isMain(column), column.local == "tableColumn" {
                        columns.append(try RichText.unescape(try scanner.required("name"), scanner))
                    }
                    try scanner.skip()
                }
            }
            try scanner.finish()
            guard columns.count == range.last.column - range.first.column + 1 else {
                throw XLSXError(
                    .invalidStructure, "a table names more or fewer columns than its range", part: part,
                    sheet: sheet)
            }
            result.append(
                XLSXTable(name: name, range: range, columns: columns, headerRowCount: header, totalsRowCount: totals))
        }
        return result.sorted { $0.range.first < $1.range.first }
    }
}

/// Texts with or without formatted runs, as in shared strings and inline cells.
enum RichText {
    /// Joins the runs. Reading aids for East Asian text are not part of it.
    static func read(_ scanner: inout PartScanner, limits: XLSXLimits) throws(XLSXError) -> String {
        var result = ""
        while let element = try scanner.child() {
            guard Spreadsheet.isMain(element) else {
                try scanner.skip()
                continue
            }
            switch element.local {
            case "t": result += try unescape(try scanner.text(), scanner)
            case "r":
                while let item = try scanner.child() {
                    if Spreadsheet.isMain(item), item.local == "t" {
                        result += try unescape(try scanner.text(), scanner)
                    } else {
                        try scanner.skip()
                    }
                }
            case "rPh", "phoneticPr", "extLst": try scanner.skip()
            default: throw scanner.invalid("unexpected element \(element.local) in a text")
            }
            guard result.utf8.count <= limits.maxTextBytes else {
                throw scanner.error(.limitExceeded, "a text exceeds \(limits.maxTextBytes) bytes")
            }
        }
        return result
    }

    /// Resolves `_x000D_`, the way the format stores characters that XML cannot hold. `_x005F_` is an underscore.
    static func unescape(_ text: String, _ scanner: PartScanner) throws(XLSXError) -> String {
        let bytes = Array(text.utf8)
        guard bytes.count >= 7, text.contains("_x") else { return text }
        var units: [UInt8] = []
        var highSurrogate: UInt32?
        var index = 0
        while index < bytes.count {
            if let value = escape(in: bytes, at: index) {
                index += 7
                if let high = highSurrogate {
                    guard 0xDC00...0xDFFF ~= value,
                        let scalar = Unicode.Scalar(0x10000 + (high - 0xD800) << 10 + (value - 0xDC00))
                    else { throw scanner.error(.invalidValue, "a text has half of a character") }
                    units += Array(String(Character(scalar)).utf8)
                    highSurrogate = nil
                } else if 0xD800...0xDBFF ~= value {
                    highSurrogate = value
                } else if let scalar = Unicode.Scalar(value) {
                    units += Array(String(Character(scalar)).utf8)
                } else {
                    throw scanner.error(.invalidValue, "a text has half of a character")
                }
                continue
            }
            guard highSurrogate == nil else { throw scanner.error(.invalidValue, "a text has half of a character") }
            units.append(bytes[index])
            index += 1
        }
        guard highSurrogate == nil else { throw scanner.error(.invalidValue, "a text has half of a character") }
        return String(decoding: units, as: UTF8.self)
    }

    private static func escape(in bytes: [UInt8], at index: Int) -> UInt32? {
        guard index + 7 <= bytes.count, bytes[index] == UInt8(ascii: "_"), bytes[index + 1] == UInt8(ascii: "x"),
            bytes[index + 6] == UInt8(ascii: "_")
        else { return nil }
        var value: UInt32 = 0
        for byte in bytes[(index + 2)..<(index + 6)] {
            guard let digit = Character(Unicode.Scalar(byte)).hexDigitValue, byte < 0x80 else { return nil }
            value = value << 4 | UInt32(digit)
        }
        return value
    }
}
