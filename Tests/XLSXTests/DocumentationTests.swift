// SPDX-License-Identifier: Apache-2.0

import Testing
import XLSX

/// The examples in the documentation.
@Suite struct DocumentationTests {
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

    func storedValue(_ value: XLSXValue) -> XLSXValue? {
        guard case .formula(let formula) = value else { return value }
        return formula.cachedValue
    }

    @Test func tableBecomesRecords() throws {
        let workbook = try XLSXReader().read(fixture("excel"))
        let sheet = try #require(workbook.sheet(named: "Products"))
        let records = records(of: try #require(sheet.tables.first), in: sheet)
        #expect(records.count == 4)
        #expect(records[0]["id"] == .text("0017"))
        #expect(try storedValue(#require(records[0]["double"])) == number("3"))
        guard case .date(let date) = records[0]["since"] else {
            Issue.record("since is a date")
            return
        }
        #expect(date.iso8601(in: workbook.dateSystem) == "2026-12-26")
    }

    @Test func roundingAndSmallerLimits() throws {
        #expect(XLSXNumber("68.400000000000006")?.roundedTo15Digits().text == "68.4")
        let reader = XLSXReader(limits: XLSXLimits(maxInputBytes: 2 << 20, maxCells: 100_000))
        #expect(try reader.read(fixture("excel")).sheets.count == 3)
    }
}
