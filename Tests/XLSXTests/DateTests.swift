// SPDX-License-Identifier: Apache-2.0
import Testing

@testable import XLSX

@Suite struct DateTests {
    private func iso(_ serial: String, _ kind: XLSXDate.Kind, _ system: XLSXDateSystem = .from1900) throws -> String? {
        XLSXDate(.serial(try #require(XLSXNumber(serial)), kind)).iso8601(in: system)
    }

    @Test func serialNumbersBecomeDates() throws {
        #expect(try iso("1", .date) == "1900-01-01")
        #expect(try iso("59", .date) == "1900-02-28")
        #expect(try iso("61", .date) == "1900-03-01")
        #expect(try iso("46382", .date) == "2026-12-26")
        #expect(try iso("2958465", .date) == "9999-12-31")
        #expect(try iso("0", .date, .from1904) == "1904-01-01")
        #expect(try iso("44920", .date, .from1904) == "2026-12-26")
        #expect(try iso("4.6382E4", .date) == "2026-12-26")
    }

    @Test(arguments: ["0", "60", "-1", "2958466", "1E400", "1E99999999999999999999"])
    func serialNumbersWithoutADateHaveNoText(serial: String) throws { #expect(try iso(serial, .date) == nil) }

    @Test func timesAreRoundedToMilliseconds() throws {
        #expect(try iso("0.28125", .time) == "06:45:00")
        #expect(try iso("0.60416666666666663", .time) == "14:30:00")
        #expect(try iso("46382.604166666664", .dateTime) == "2026-12-26T14:30:00")
        #expect(try iso("46382.000011574074", .dateTime) == "2026-12-26T00:00:01")
        #expect(try iso("46382.999999999999", .dateTime) == "2026-12-27T00:00:00")
        #expect(try iso("0.0000057870370370", .time) == "00:00:00.500")
    }

    @Test func nothingBehindTheFormatIsLost() throws {
        #expect(try iso("46382.5", .date) == "2026-12-26T12:00:00")
        #expect(try iso("46382.5", .time) == "2026-12-26T12:00:00")
        #expect(try iso("1.5", .duration) == "PT36H")
        #expect(try iso("0", .duration) == "PT0S")
    }

    @Test(arguments: [
        ("General", NumberFormat.number), ("0.00", .number), ("#,##0.00 \"days\"", .number), ("0.00E+00", .number),
        ("[Red]-0.00", .number), ("#,##0\\ [$€-407]", .number), ("@", .number), ("_-* #,##0_-", .number), ("", .number),
        ("yyyy\\-mm\\-dd;@", .date(.date)), ("[$-F800]dddd\\,\\ mmmm\\ dd", .date(.date)), ("mmm", .date(.date)),
        ("d/m/yy h:mm", .date(.dateTime)), ("h:mm AM/PM", .date(.time)), ("mm:ss.0", .date(.time)),
        ("[h]:mm:ss", .date(.duration)), ("[MM]:ss", .date(.duration)), ("0;yyyy", .unclear),
    ])
    func formatCodesAreClassified(code: String, expected: NumberFormat) {
        #expect(NumberFormat(code: code) == expected)
    }

    @Test func theFormatDecidesWhetherACellIsADate() throws {
        let styles = Book.styles("yyyy-mm-dd", "0;yyyy")
        let date = XLSXDate(.serial(try #require(XLSXNumber("46382")), .date))
        #expect(try Book(cell: "<c s=\"1\"><v>46382</v></c>", styles: styles).value() == .date(date))
        #expect(try Book(cell: "<c s=\"0\"><v>46382</v></c>", styles: styles).value() == number("46382"))
        #expect(Book(cell: "<c s=\"2\"><v>46382</v></c>", styles: styles).error()?.code == .unsupported)
        let builtIn = "<cellXfs><xf numFmtId=\"14\"/></cellXfs>"
        #expect(try Book(cell: "<c><v>46382</v></c>", styles: builtIn).value() == .date(date))
    }

    @Test func aDateStoredAsTextIsKept() throws {
        let value = try Book(cell: "<c t=\"d\"><v>2026-12-26</v></c>").value()
        #expect(value == .date(XLSXDate(.iso8601("2026-12-26"))))
    }

    @Test func theDateSystemIsReported() throws {
        #expect(try Book().read().dateSystem == .from1900)
        #expect(try Book(workbookPr: "<workbookPr date1904=\"1\"/>").read().dateSystem == .from1904)
    }
}
