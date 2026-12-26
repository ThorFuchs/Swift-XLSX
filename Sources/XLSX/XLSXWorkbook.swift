// SPDX-License-Identifier: Apache-2.0

/// A workbook as it is stored in the file. Nothing is computed, converted or filled in.
public struct XLSXWorkbook: Sendable, Hashable {
    /// The worksheets in the order of their tabs.
    public let sheets: [XLSXSheet]
    /// The names of sheets without cells, such as chart sheets. They are not read.
    public let otherSheets: [String]
    public let definedNames: [XLSXDefinedName]
    /// How date cells count their days.
    public let dateSystem: XLSXDateSystem

    /// The worksheet with exactly this name. Letter case counts.
    public func sheet(named name: String) -> XLSXSheet? {
        sheets.first { $0.name.unicodeScalars.elementsEqual(name.unicodeScalars) }
    }
}

public struct XLSXSheet: Sendable, Hashable {
    public enum Visibility: String, Sendable, Hashable {
        case visible, hidden
        /// Hidden so that only a program can show it again.
        case veryHidden
    }

    public let name: String
    public let visibility: Visibility
    /// The rows that are present in the file, in ascending order.
    public let rows: [XLSXRow]
    /// Merged ranges. Only the first cell of a range has a value.
    public let mergedRanges: [XLSXRange]
    public let tables: [XLSXTable]

    /// The cell at a position. Nil if the file has no such cell, which is not the same as an empty text.
    public subscript(reference: XLSXCellReference) -> XLSXCell? {
        guard let row = Self.search(rows, for: reference.row, by: { $0.number }) else { return nil }
        return Self.search(row.cells, for: reference.column, by: { $0.reference.column })
    }

    private static func search<Element>(_ items: [Element], for key: Int, by value: (Element) -> Int) -> Element? {
        var low = 0
        var high = items.count
        while low < high {
            let middle = (low + high) / 2
            if value(items[middle]) < key { low = middle + 1 } else { high = middle }
        }
        return low < items.count && value(items[low]) == key ? items[low] : nil
    }
}

public struct XLSXRow: Sendable, Hashable {
    /// The 1-based number of the row.
    public let number: Int
    /// Whether the row is hidden, for example by a filter.
    public let isHidden: Bool
    /// The cells that are present in the file, in ascending order.
    public let cells: [XLSXCell]
}

public struct XLSXCell: Sendable, Hashable {
    public let reference: XLSXCellReference
    public let value: XLSXValue
}

/// The stored value of a cell.
public indirect enum XLSXValue: Sendable, Hashable {
    /// The cell is present, usually for its format, but has no value.
    case empty
    /// A text, exactly as stored. It may be empty.
    case text(String)
    case number(XLSXNumber)
    /// A number that its format shows as a date, a time or a duration, or a date stored as text.
    case date(XLSXDate)
    case boolean(Bool)
    /// An error such as `#N/A`.
    case error(String)
    /// A formula. This reader never calculates one.
    case formula(XLSXFormula)
}

public struct XLSXFormula: Sendable, Hashable {
    /// The text of the formula without `=`. Nil if the cell only refers to a formula it shares with another cell.
    public let expression: String?
    /// The result that the last program stored, which can be out of date. Nil if there is none.
    public let cachedValue: XLSXValue?

    public init(expression: String?, cachedValue: XLSXValue?) {
        self.expression = expression
        self.cachedValue = cachedValue
    }
}

/// A range that was formatted as a table.
public struct XLSXTable: Sendable, Hashable {
    /// The name used in formulas, unique in the workbook.
    public let name: String
    /// The whole table with its header and totals rows.
    public let range: XLSXRange
    /// The names of the columns, from left to right.
    public let columns: [String]
    /// 0 or 1.
    public let headerRowCount: Int
    public let totalsRowCount: Int
}

public struct XLSXDefinedName: Sendable, Hashable {
    public let name: String
    /// The name of the sheet to which the name is limited. Nil for the whole workbook.
    public let sheet: String?
    /// The formula behind the name, such as `Products!$A$1:$C$5`. It is not evaluated.
    public let expression: String
}
