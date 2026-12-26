// SPDX-License-Identifier: Apache-2.0
import Testing

@testable import XLSX

@Suite struct WorkbookTests {
    @Test func positionsAreOptionalButMustAscend() throws {
        let sheet = try Book(
            rows: "<row><c><v>1</v></c><c r=\"D1\"><v>2</v></c><c><v>3</v></c></row><row r=\"7\"/><row/>"
        )
        .read().sheets[0]
        #expect(sheet.rows.map(\.number) == [1, 7, 8])
        #expect(sheet.rows[0].cells.map(\.reference.description) == ["A1", "D1", "E1"])
        for rows in [
            "<row r=\"2\"/><row r=\"1\"/>", "<row r=\"1\"/><row r=\"1\"/>", "<row r=\"0\"/>", "<row r=\"1048577\"/>",
            "<row r=\"1\"><c r=\"B1\"/><c r=\"A1\"/></row>", "<row r=\"1\"><c r=\"A1\"/><c r=\"A1\"/></row>",
            "<row r=\"1\"><c r=\"A2\"/></row>", "<row r=\"1\"><c r=\"XFD1\"/><c/></row>",
        ] { #expect(Book(rows: rows).error()?.code == .invalidStructure, "\(rows)") }
    }

    @Test func hiddenRowsAndMergedRangesAreReported() throws {
        let sheet = try Book(rows: "<row hidden=\"1\"/>", after: "<mergeCells><mergeCell ref=\"A1:B2\"/></mergeCells>")
            .read().sheets[0]
        #expect(sheet.rows[0].isHidden)
        #expect(sheet.mergedRanges.map(\.description) == ["A1:B2"])
    }

    @Test func strictFilesAndOtherPrefixesAreRead() throws {
        var book = Book(cell: "<c><v>1</v></c>")
        book.parts = book.parts.mapValues {
            $0.replacing(Book.main, with: "http://purl.oclc.org/ooxml/spreadsheetml/main")
                .replacing(Book.rel, with: "http://purl.oclc.org/ooxml/officeDocument/relationships")
        }
        #expect(try book.value() == number("1"))
        var prefixed = Book()
        prefixed.parts["xl/worksheets/sheet1.xml"] = """
            <x:worksheet xmlns:x="\(Book.main)"><x:sheetData><x:row><x:c><x:v>1</x:v></x:c></x:row></x:sheetData></x:worksheet>
            """
        #expect(try prefixed.value() == number("1"))
    }

    @Test func documentsTemplatesAndMacroWorkbooksAreRefused() {
        var macro = Book()
        macro.parts["[Content_Types].xml"] = macro.parts["[Content_Types].xml"]?.replacing(
            Spreadsheet.workbookType, with: "application/vnd.ms-excel.sheet.macroEnabled.main+xml")
        #expect(macro.error()?.code == .notAWorkbook)
        var archive = Book()
        archive.parts = ["a.txt": "a"]
        #expect(archive.error()?.code == .notAWorkbook)
    }

    @Test func brokenRelationshipsAreRefused() {
        var missing = Book()
        missing.parts["xl/worksheets/sheet1.xml"] = nil
        #expect(missing.error()?.code == .missingPart)
        let source = "xl/_rels/workbook.xml.rels"
        for (target, code) in [
            ("../../../etc/passwd", XLSXError.Code.invalidStructure), ("%2e%2e/%2e%2e/%2e%2e/x", .invalidStructure),
        ] {
            var book = Book()
            book.parts[source] = book.parts[source]?.replacing("worksheets/sheet1.xml", with: target)
            #expect(book.error()?.code == code)
        }
        var external = Book()
        external.parts[source] = external.parts[source]?.replacing(
            "Target=\"worksheets/sheet1.xml\"", with: "Target=\"https://example.com/a.xml\" TargetMode=\"External\"")
        #expect(external.error()?.code == .unsupported)
        var twice = Book()
        twice.parts[source] = twice.parts[source]?.replacing(
            "</Relationships>", with: "<Relationship Id=\"s1\" Type=\"x\" Target=\"y\"/></Relationships>")
        #expect(twice.error()?.code == .invalidStructure)
    }

    @Test func aRequiredExtensionIsRefused() {
        var book = Book()
        let part = "xl/worksheets/sheet1.xml"
        book.parts[part] = book.parts[part]?.replacing(
            "<worksheet ",
            with:
                "<worksheet xmlns:m=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" m:MustUnderstand=\"z\" "
        )
        #expect(book.error()?.code == .unsupported)
        #expect(Book(rows: "<m:AlternateContent xmlns:m=\"m\"/>").error()?.code == .unsupported)
    }

    @Test func oldAndProtectedFilesAreNamed() {
        let bytes: [UInt8] = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0]
        #expect(throws: XLSXError.self) { try XLSXReader().read(bytes) }
        do { _ = try XLSXReader().read(bytes) } catch { #expect(error.code == .encryptedOrLegacyFile) }
        do { _ = try XLSXReader().read([1, 2, 3]) } catch { #expect(error.code == .invalidArchive) }
    }

    @Test func everyLimitIsEnforced() {
        let book = Book(
            rows: "<row><c t=\"s\"><v>0</v></c><c><v>2</v></c></row><row/>",
            strings: ["<t>\(String(repeating: "a", count: 200))</t>"])
        #expect(book.error() == nil)
        for limits in [
            XLSXLimits(maxInputBytes: 100), XLSXLimits(maxEntries: 2), XLSXLimits(maxPartBytes: 100),
            XLSXLimits(maxTotalBytes: 500), XLSXLimits(maxRowsPerSheet: 1), XLSXLimits(maxCells: 1),
            XLSXLimits(maxTextBytes: 150), XLSXLimits(maxSheets: 0),
        ] { #expect(book.error(limits: limits)?.code == .limitExceeded, "\(limits)") }
    }

    @Test func aCancelledTaskStops() async throws {
        let bytes = try Book(rows: "<row/>").bytes
        let task = Task { () -> XLSXError.Code? in
            while !Task.isCancelled { await Task.yield() }
            do throws(XLSXError) { _ = try XLSXReader().read(bytes) } catch { return error.code }
            return nil
        }
        task.cancel()
        #expect(await task.value == .cancelled)
    }

    @Test func damagedFilesFailWithoutCrashing() throws {
        var random = SystemRandomNumberGenerator()
        let original = Book(
            rows:
                "<row r=\"1\"><c r=\"A1\" t=\"s\"><v>0</v></c><c r=\"B1\" s=\"1\"><f>A1&amp;\"x\"</f><v>2.5</v></c></row>",
            strings: ["<r><t>a_x000D_</t></r>"], styles: Book.styles("yyyy"))
        for part in original.parts.keys.sorted() {
            let source = Array(original.parts[part]!.utf8)
            for length in stride(from: 0, to: source.count, by: 7) {
                var book = original
                book.parts[part] = String(decoding: source[..<length], as: UTF8.self)
                #expect(book.error() != nil, "\(part) cut at \(length)")
            }
            for _ in 0..<150 {
                var bytes = source
                bytes[Int.random(in: 0..<bytes.count, using: &random)] = UInt8.random(in: 0x20..<0x7F, using: &random)
                var book = original
                book.parts[part] = String(decoding: bytes, as: UTF8.self)
                _ = book.error()
            }
        }
    }
}

@Suite struct FixtureTests {
    private func values(_ sheet: XLSXSheet, _ range: String) throws -> [XLSXValue?] {
        try range.split(separator: " ").map { sheet[try #require(XLSXCellReference(String($0)))]?.value }
    }

    @Test(arguments: ["openpyxl", "libreoffice"])
    func bothProgramsStoreTheSameContent(name: String) throws {
        let book = try XLSXReader().read(fixture(name))
        #expect(book.sheets.map(\.name) == ["Products", "Hidden"])
        #expect(book.sheets.map(\.visibility) == [.visible, .hidden])
        #expect(book.definedNames == [XLSXDefinedName(name: "first_price", sheet: nil, expression: "Products!$C$2")])
        let sheet = try #require(book.sheet(named: "Products"))
        #expect(
            try values(sheet, "A2 B3 B4 B6 B5 A8") == [
                .text("0017"), .text(" Ink & <blue> "), .text("Größe 北京 😀"), .text("after a gap"), nil, .text("merged"),
            ])
        #expect(try values(sheet, "C2 C4") == [number("1.5"), number("12345678901")])
        let dates = try values(sheet, "D2 D3 D4").map { value -> String? in
            guard case .date(let date) = value else { return nil }
            return date.iso8601(in: book.dateSystem)
        }
        #expect(dates == ["2026-12-26", "2026-01-02T14:30:00", "06:45:00"])
        #expect(sheet.mergedRanges.map(\.description) == ["A8:C8"])
        let table = try #require(sheet.tables.first)
        #expect(table.name == "tbl_products" && table.range.description == "A1:F4" && table.headerRowCount == 1)
        #expect(table.columns == ["id", "name", "price", "since", "active", "total"])
        #expect(try values(book.sheets[1], "A1") == [number("17")])
    }

    /// The programs differ in what they store for the same input, and the reader shows it.
    @Test func programsStoreSomeValuesDifferently() throws {
        let openpyxl = try XLSXReader().read(fixture("openpyxl")).sheets[0]
        let libreOffice = try XLSXReader().read(fixture("libreoffice")).sheets[0]
        #expect(try values(openpyxl, "C3") == [number("68.40000000000001")])
        #expect(try values(libreOffice, "C3") == [number("68.4")])
        #expect(
            try values(openpyxl, "E2 F2") == [
                .boolean(true), .formula(XLSXFormula(expression: "C2*2", cachedValue: nil)),
            ])
        #expect(
            try values(libreOffice, "E2 F2") == [
                .formula(XLSXFormula(expression: "TRUE()", cachedValue: .boolean(true))),
                .formula(XLSXFormula(expression: "C2*2", cachedValue: number("3"))),
            ])
    }

    @Test func xlsxWriterWorkbookWithThe1904System() throws {
        let book = try XLSXReader().read(fixture("xlsxwriter"))
        #expect(book.dateSystem == .from1904)
        #expect(book.otherSheets == ["Chart"])
        let sheet = book.sheets[0]
        guard case .date(let day) = try values(sheet, "A3")[0], case .date(let hours) = try values(sheet, "B3")[0]
        else {
            Issue.record("A3 and B3 are dates")
            return
        }
        #expect(day.iso8601(in: book.dateSystem) == "2026-12-26")
        #expect(hours.iso8601(in: book.dateSystem) == "PT36H")
        #expect(try values(sheet, "B5 A6 B6") == [.empty, .text("plain bold end"), .text("line\nbreak _x000D_ \u{1}")])
    }

    /// `Scripts/make-template.py` wrote the workbook, and both programs saved it again.
    @Test(arguments: ["excel", "numbers"])
    func excelAndNumbersKeepTheContent(name: String) throws {
        let book = try XLSXReader().read(fixture(name))
        #expect(book.dateSystem == .from1900)
        let products = try #require(book.sheet(named: "Products"))
        #expect(
            try values(products, "A2 B3 B4 A10") == [
                .text("0017"), .text("Ink, blue"), .text("Größe 北京 😀"), .text("after a gap"),
            ])
        #expect(try values(products, "C2 C4 C5") == [number("1.5"), number("0.1"), number("1234.56")])
        #expect(try values(products, "E2 E3") == [.boolean(true), .boolean(false)])
        #expect(try values(products, "F2") == [.formula(XLSXFormula(expression: "C2*2", cachedValue: number("3")))])
        #expect(products.mergedRanges.map(\.description) == ["A8:C8"])

        let sheet = try #require(book.sheet(named: "Values"))
        let dates = try (values(products, "D2 D3 D4 D5") + values(sheet, "B2 B4 B5")).map { value -> String? in
            guard case .date(let date) = value else { return nil }
            return date.iso8601(in: book.dateSystem)
        }
        #expect(
            dates == [
                "2026-12-26", "1999-12-31", "2024-02-29", "1900-03-01", "2026-01-02T14:30:00", "PT36H", "2026-12-26",
            ])
        #expect(try values(sheet, "B9 B10 B11") == [number("17"), number("123456789012345"), number("-42")])
        #expect(
            try values(sheet, "B18 B19 B20 B21 B22 B23") == [
                .text("first\nsecond"), .text("  text  "), .text("<b>&amp;</b>"), .text("_x0041_"),
                .text("plain bold end"), .empty,
            ])
        #expect(
            try values(sheet, "B13 B15") == [
                .formula(XLSXFormula(expression: "\"a\"&\"b\"", cachedValue: .text("ab"))),
                .formula(XLSXFormula(expression: "1=1", cachedValue: .boolean(true))),
            ])
        #expect(sheet.rows.first { $0.number == 25 }?.isHidden == true)
    }

    @Test func excelStoresBinaryRoundingAndErrors() throws {
        let book = try XLSXReader().read(fixture("excel"))
        #expect(book.sheets.map(\.name) == ["Products", "Values", "Hidden"])
        #expect(book.sheets.map(\.visibility) == [.visible, .visible, .hidden])
        let table = try #require(book.sheets[0].tables.first)
        #expect(table.name == "tbl_products" && table.range.description == "A1:F5")
        #expect(try values(book.sheets[0], "C3") == [number("68.400000000000006")])
        #expect(
            try values(book.sheets[1], "B6 B8") == [number("7.4999999999999997E-2"), number("1.2500000000000001E-5")])
        guard case .number(let percent) = try values(book.sheets[1], "B6")[0] else {
            Issue.record("B6 is a number")
            return
        }
        #expect(percent.roundedTo15Digits() == XLSXNumber("7.5E-2"))
        #expect(
            try values(book.sheets[1], "B14 B16 B17") == [
                .formula(XLSXFormula(expression: "\"\"", cachedValue: .text(""))),
                .formula(XLSXFormula(expression: "1/0", cachedValue: .error("#DIV/0!"))),
                .formula(XLSXFormula(expression: "NA()", cachedValue: .error("#N/A"))),
            ])
    }

    /// Numbers changes the workbook when it exports it. The reader shows what is in the file.
    @Test func numbersChangesSomeContent() throws {
        let book = try XLSXReader().read(fixture("numbers"))
        #expect(book.sheets.map(\.name) == ["Export Summary", "Products", "Values", "Hidden"])
        #expect(book.sheets.allSatisfy { $0.visibility == .visible && $0.tables.isEmpty })
        let sheet = book.sheets[2]
        #expect(try values(book.sheets[1], "C3 G2") == [number("68.40000000000001"), .empty])
        #expect(
            try values(sheet, "B16 B17") == [
                .formula(XLSXFormula(expression: "1/0", cachedValue: nil)), number("0"),
            ])
        guard case .date(let time) = try values(sheet, "B3")[0] else {
            Issue.record("B3 is a date")
            return
        }
        #expect(time.iso8601(in: book.dateSystem) == "1900-01-01T06:45:00")
    }

    /// Numbers writes ZIP64 records even for small files. The limits apply to them too.
    @Test func limitsApplyToZIP64Entries() throws {
        let bytes = try fixture("numbers")
        for limits in [XLSXLimits(maxPartBytes: 1_000), XLSXLimits(maxTotalBytes: 10_000)] {
            do throws(XLSXError) {
                _ = try XLSXReader(limits: limits).read(bytes)
                Issue.record("the workbook was read")
            } catch {
                #expect(error.code == .limitExceeded)
            }
        }
    }
}
