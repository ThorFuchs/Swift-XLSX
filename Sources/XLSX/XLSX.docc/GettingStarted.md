# Getting Started

Add the package, read a workbook and turn a table into records.

## Add the package

```swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-XLSX.git", from: "0.1.0")
],
targets: [
    .target(name: "App", dependencies: [.product(name: "XLSX", package: "Swift-XLSX")])
]
```

The package needs Swift 6.4 or later and runs on macOS 15, iOS 18 and Linux. On Linux, install `zlib1g-dev`.

## Read cells

The reader takes the bytes of the file. Where they come from is up to you.

```swift
import Foundation
import XLSX

let bytes = [UInt8](try Data(contentsOf: url))
let workbook = try XLSXReader().read(bytes)
guard let sheet = workbook.sheet(named: "Products") else { return }

if let reference = XLSXCellReference("A2"), let cell = sheet[reference] {
    print(cell.value)
}
```

``XLSXSheet/rows`` and ``XLSXRow/cells`` hold only what is present in the file. Gaps are not filled, so use
``XLSXRow/number`` and ``XLSXCell/reference`` for the position and never the index in the array.

## Turn a table into records

A range that was formatted as a table in the program has a name, a range and column names:

```swift
func records(of table: XLSXTable, in sheet: XLSXSheet) -> [[String: XLSXValue]] {
    let firstRow = table.range.first.row + table.headerRowCount
    let lastRow = table.range.last.row - table.totalsRowCount
    return sheet.rows.filter { firstRow <= $0.number && $0.number <= lastRow }.map { row in
        var record: [String: XLSXValue] = [:]
        for cell in row.cells where table.range.contains(cell.reference) {
            record[table.columns[cell.reference.column - table.range.first.column]] = cell.value
        }
        return record
    }
}
```

A missing cell has no entry in the record. A blank cell has the entry ``XLSXValue/empty``. A row of the table without any
cell in the file gives no record.

## Next steps

- <doc:CellValues> explains every kind of value.
- <doc:WhatProgramsStore> lists where Excel, Numbers, LibreOffice and openpyxl differ.
- <doc:LimitsAndErrors> covers files from people you do not know.
