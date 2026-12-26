// SPDX-License-Identifier: Apache-2.0

/// The position of a cell, such as `B7`.
public struct XLSXCellReference: Sendable, Hashable, Comparable, CustomStringConvertible {
    public static let maxRow = 1_048_576
    public static let maxColumn = 16_384

    /// The 1-based row.
    public let row: Int
    /// The 1-based column: 1 is `A`.
    public let column: Int

    /// Nil outside the bounds of a sheet.
    public init?(row: Int, column: Int) {
        guard 1...Self.maxRow ~= row, 1...Self.maxColumn ~= column else { return nil }
        self.row = row
        self.column = column
    }

    /// Reads `B7` or, as in ranges, `$B$7`. Nil for anything else.
    public init?(_ text: String) {
        var row = 0
        var column = 0
        var rest = text.utf8[...]
        if rest.first == UInt8(ascii: "$") { rest.removeFirst() }
        while let byte = rest.first, (0x41...0x5A).contains(byte), column <= Self.maxColumn {
            column = column * 26 + Int(byte - 0x40)
            rest.removeFirst()
        }
        if rest.first == UInt8(ascii: "$") { rest.removeFirst() }
        guard let first = rest.first, first != UInt8(ascii: "0") else { return nil }
        while let byte = rest.first, (0x30...0x39).contains(byte), row <= Self.maxRow {
            row = row * 10 + Int(byte - 0x30)
            rest.removeFirst()
        }
        guard rest.isEmpty else { return nil }
        self.init(row: row, column: column)
    }

    /// The letters of the column, such as `AA`.
    public var columnName: String {
        var letters: [UInt8] = []
        var rest = column
        while rest > 0 {
            letters.append(0x41 + UInt8((rest - 1) % 26))
            rest = (rest - 1) / 26
        }
        return String(decoding: letters.reversed(), as: UTF8.self)
    }

    public var description: String { "\(columnName)\(row)" }

    /// Orders by row, then by column.
    public static func < (left: Self, right: Self) -> Bool { (left.row, left.column) < (right.row, right.column) }
}

/// A rectangle of cells, such as `A1:C5`.
public struct XLSXRange: Sendable, Hashable, CustomStringConvertible {
    public let first: XLSXCellReference
    public let last: XLSXCellReference

    /// Nil unless `first` is the top left and `last` the bottom right corner.
    public init?(first: XLSXCellReference, last: XLSXCellReference) {
        guard first.row <= last.row, first.column <= last.column else { return nil }
        self.first = first
        self.last = last
    }

    /// Reads `A1:C5` or `A1`. Nil for anything else.
    public init?(_ text: String) {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let first = XLSXCellReference(String(parts[0])),
            let last = XLSXCellReference(String(parts[parts.count - 1]))
        else { return nil }
        self.init(first: first, last: last)
    }

    public func contains(_ cell: XLSXCellReference) -> Bool {
        first.row...last.row ~= cell.row && first.column...last.column ~= cell.column
    }

    public var description: String { "\(first):\(last)" }
}
