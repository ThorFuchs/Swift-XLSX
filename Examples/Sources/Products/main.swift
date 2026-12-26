import Foundation
import XLSX

let url = URL(filePath: CommandLine.arguments[1])
let workbook = try XLSXReader().read([UInt8](Data(contentsOf: url)))

guard let sheet = workbook.sheet(named: "Products") else { exit(1) }

for row in sheet.rows.prefix(4) {
    for cell in row.cells {
        switch cell.value {
        case .text(let text): print(cell.reference, "text   ", text)
        case .number(let number): print(cell.reference, "number ", number.text)
        case .date(let date): print(cell.reference, "date   ", date.iso8601(in: workbook.dateSystem) ?? "-")
        case .boolean(let flag): print(cell.reference, "boolean", flag)
        case .error(let code): print(cell.reference, "error  ", code)
        case .formula(let formula): print(cell.reference, "formula", formula.expression ?? "shared")
        case .empty: break
        }
    }
}
