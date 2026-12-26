// SPDX-License-Identifier: Apache-2.0
import Testing

@testable import XLSX

@Suite struct CellTests {
    @Test(arguments: [
        "1.50", "9007199254740993", "68.400000000000006", "-0", "1E-5", "1.7976931348623157E+308", "0017",
    ])
    func numbersKeepTheirStoredText(text: String) throws {
        #expect(try Book(cell: "<c r=\"A1\"><v>\(text)</v></c>").value() == number(text))
    }

    @Test(arguments: ["", " 1", "1,5", "NaN", "INF", "0x10", "1e", "."])
    func otherNumbersAreRefused(text: String) {
        let error = Book(cell: "<c r=\"A1\"><v>\(text)</v></c>").error()
        #expect(error?.code == .invalidValue)
        #expect(error?.sheet == "Data")
        #expect(error?.cell == XLSXCellReference("A1"))
    }

    @Test func aTextOfDigitsStaysAText() throws {
        #expect(try Book(cell: "<c t=\"s\"><v>0</v></c>", strings: ["<t>0017</t>"]).value() == .text("0017"))
        #expect(try Book(cell: "<c t=\"inlineStr\"><is><t>0017</t></is></c>").value() == .text("0017"))
        #expect(try Book(cell: "<c t=\"str\"><v>0017</v></c>").value() == .text("0017"))
    }

    @Test func runsAreJoinedAndReadingAidsLeftOut() throws {
        let item =
            "<r><t>東</t></r><r><rPr><b/></rPr><t xml:space=\"preserve\">京 </t></r><rPh sb=\"0\" eb=\"2\"><t>トウ</t></rPh>"
        #expect(try Book(cell: "<c t=\"s\"><v>0</v></c>", strings: [item]).value() == .text("東京 "))
    }

    @Test func escapedCharactersAreResolved() throws {
        let texts = ["a_x000D_b": "a\rb", "_x005F_x000D_": "_x000D_", "_xD83D__xDE00_": "😀", "_x00g0_": "_x00g0_"]
        for (stored, expected) in texts {
            #expect(try Book(cell: "<c t=\"str\"><v>\(stored)</v></c>").value() == .text(expected))
        }
        for broken in ["_xD83D_", "_xD83D_a", "_xDE00_", "_xD83D__x0041_"] {
            #expect(Book(cell: "<c t=\"str\"><v>\(broken)</v></c>").error()?.code == .invalidValue)
        }
    }

    @Test func missingEmptyAndBlankCellsDiffer() throws {
        let book = Book(rows: "<row r=\"1\"><c r=\"A1\" t=\"str\"><v></v></c><c r=\"C1\" s=\"0\"/></row>")
        let sheet = try book.read().sheets[0]
        #expect(sheet[try #require(XLSXCellReference("A1"))]?.value == .text(""))
        #expect(sheet[try #require(XLSXCellReference("B1"))] == nil)
        #expect(sheet[try #require(XLSXCellReference("C1"))]?.value == .empty)
    }

    @Test func booleansAndErrorsHaveTheirOwnCases() throws {
        #expect(try Book(cell: "<c t=\"b\"><v>1</v></c>").value() == .boolean(true))
        #expect(try Book(cell: "<c t=\"b\"><v>0</v></c>").value() == .boolean(false))
        #expect(try Book(cell: "<c t=\"e\"><v>#N/A</v></c>").value() == .error("#N/A"))
        #expect(Book(cell: "<c t=\"b\"><v>yes</v></c>").error()?.code == .invalidValue)
        #expect(Book(cell: "<c t=\"e\"><v>N/A</v></c>").error()?.code == .invalidValue)
        #expect(Book(cell: "<c t=\"z\"><v>1</v></c>").error()?.code == .unsupported)
    }

    @Test func aFormulaKeepsItsStoredResultApart() throws {
        let stored = try Book(cell: "<c><f>1+1</f><v>2</v></c>").value()
        #expect(try stored == .formula(XLSXFormula(expression: "1+1", cachedValue: number("2"))))
        let shared = try Book(cell: "<c t=\"str\"><f t=\"shared\" si=\"0\"/><v></v></c>").value()
        #expect(shared == .formula(XLSXFormula(expression: nil, cachedValue: .text(""))))
        let open = try Book(cell: "<c><f>1+1</f><v/></c>").value()
        #expect(open == .formula(XLSXFormula(expression: "1+1", cachedValue: nil)))
    }

    @Test(arguments: ["1", "-1", "x", ""])
    func aTextThatDoesNotExistIsRefused(index: String) {
        #expect(Book(cell: "<c t=\"s\"><v>\(index)</v></c>", strings: ["<t>a</t>"]).error()?.code == .invalidValue)
    }

    @Test(arguments: [
        "<c><v>1</v><v>2</v></c>", "<c><v>1</v><is><t>a</t></is></c>", "<c><is><t>a</t></is></c>",
        "<c s=\"1\"><v>1</v></c>",
        "<c><w/></c>", "<c><v>1<b/></v></c>",
    ])
    func contradictoryCellsAreRefused(cell: String) {
        #expect([.invalidStructure, .malformedXML].contains(Book(cell: cell).error()?.code))
    }
}

@Suite struct NumberTests {
    @Test(arguments: [
        ("+1", "1"), (".5", "0.5"), ("5.", "5"), ("007", "7"), ("-007.50e+05", "-7.50e+05"), ("-.5E3", "-0.5E3"),
        ("000", "0"), ("-0", "-0"), ("00.10", "0.10"), ("1.50", "1.50"), ("9007199254740993", "9007199254740993"),
    ])
    func jsonTextOnlyChangesTheSpelling(stored: String, expected: String) throws {
        let number = try #require(XLSXNumber(stored))
        #expect(number.text == stored)
        #expect(number.jsonText == expected)
    }

    @Test(arguments: [
        ("68.400000000000006", "68.4"), ("68.40000000000001", "68.4"), ("1.50", "1.50"), ("0.1", "0.1"),
        ("0.30000000000000004", "0.3"), ("-0.30000000000000004", "-0.3"), ("9.9999999999999999E-5", "10E-5"),
        ("999999999999999.95", "1000000000000000"), ("9007199254740993", "9007199254740990"),
        ("1.2345678901234567E+20", "1.23456789012346E+20"), ("0.000123456789012345678", "0.000123456789012346"),
        ("100000000000000000000", "100000000000000000000"),
    ])
    func roundsTo15DigitsOnRequest(stored: String, expected: String) throws {
        #expect(try #require(XLSXNumber(stored)).roundedTo15Digits().text == expected)
    }
}

@Suite struct ReferenceTests {
    @Test func referencesRoundTrip() throws {
        for (text, row, column) in [("A1", 1, 1), ("Z9", 9, 26), ("AA10", 10, 27), ("XFD1048576", 1_048_576, 16_384)] {
            let reference = try #require(XLSXCellReference(text))
            #expect(reference.row == row && reference.column == column && reference.description == text)
        }
        #expect(XLSXCellReference("$B$7") == XLSXCellReference(row: 7, column: 2))
    }

    @Test(arguments: [
        "", "A", "1", "A0", "A01", "a1", "XFE1", "A1048577", "A1B", "AAAAAAAAAAAAAAAAAAAAAA1", "A99999999999999999999",
    ])
    func otherTextIsRefused(text: String) { #expect(XLSXCellReference(text) == nil) }

    @Test func rangesNeedTheirCornersInOrder() throws {
        let range = try #require(XLSXRange("B2:C4"))
        #expect(range.contains(try #require(XLSXCellReference("C3"))))
        #expect(!range.contains(try #require(XLSXCellReference("A3"))))
        #expect(XLSXRange("C4:B2") == nil)
        #expect(XLSXRange("A1:B2:C3") == nil)
    }
}
