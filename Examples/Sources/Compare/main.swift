// SPDX-License-Identifier: Apache-2.0
// Prints what two files store for the same workbook, one case per line, separated by tabs.
//
//     swift run --package-path Examples Compare FIRST.xlsx SECOND.xlsx

import Foundation
import XLSX

let books = try CommandLine.arguments.dropFirst().map { path in
    try XLSXReader().read([UInt8](Data(contentsOf: URL(filePath: path))))
}

func text(_ value: XLSXValue?, in book: XLSXWorkbook) -> String {
    switch value {
    case nil: "no cell"
    case .empty: "blank"
    case .text(let text): "text \(text)"
    case .number(let number): "number \(number.text)"
    case .date(let date): "date \(date.iso8601(in: book.dateSystem) ?? "-")"
    case .boolean(let flag): "boolean \(flag)"
    case .error(let code): "error \(code)"
    case .formula(let formula):
        "formula \(formula.expression ?? "shared"), " + (formula.cachedValue.map { text($0, in: book) } ?? "no result")
    }
}

func show(_ label: String, _ describe: (XLSXWorkbook) -> String) {
    print(([label] + books.map(describe)).joined(separator: "\t"))
}

func show(_ label: String, sheet: String, cell: String) {
    show(label) { book in
        text(XLSXCellReference(cell).flatMap { book.sheet(named: sheet)?[$0]?.value }, in: book)
    }
}

show("ID 0017", sheet: "Products", cell: "A2")
show("Price 68.4", sheet: "Products", cell: "C3")
show("Date 26 December 2026", sheet: "Products", cell: "D2")
show("Formula =C2*2", sheet: "Products", cell: "F2")
show("Time 06:45", sheet: "Values", cell: "B3")
show("Formula =1/0", sheet: "Values", cell: "B16")
show("Formula =NA()", sheet: "Values", cell: "B17")
show("One table") { "\($0.sheets.map(\.tables.count).reduce(0, +))" }
show("Three sheets, one hidden") { book in
    let hidden = book.sheets.count { $0.visibility != .visible }
    return "\(book.sheets.count) sheets, \(hidden) hidden"
}
