// SPDX-License-Identifier: Apache-2.0
import Foundation
import Testing
import ZIPDeflate
import ZIPFormat

@testable import XLSX

/// Builds small workbooks from raw XML, so that a test can say exactly what the file contains.
struct Book {
    static let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    static let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    static let package = "http://schemas.openxmlformats.org/package/2006/relationships"

    var parts: [String: String]

    /// One sheet named `Data` with the given rows and what follows them.
    init(
        rows: String = "", after: String = "", strings: [String]? = nil, styles: String? = nil, workbookPr: String = ""
    ) {
        var types = ""
        var relationships = "<Relationship Id=\"s1\" Type=\"\(Self.rel)/worksheet\" Target=\"worksheets/sheet1.xml\"/>"
        parts = [:]
        if let strings {
            relationships +=
                "<Relationship Id=\"t\" Type=\"\(Self.rel)/sharedStrings\" Target=\"/xl/sharedStrings.xml\"/>"
            parts["xl/sharedStrings.xml"] =
                "<sst xmlns=\"\(Self.main)\">\(strings.map { "<si>\($0)</si>" }.joined())</sst>"
        }
        if let styles {
            relationships += "<Relationship Id=\"f\" Type=\"\(Self.rel)/styles\" Target=\"styles.xml\"/>"
            parts["xl/styles.xml"] = "<styleSheet xmlns=\"\(Self.main)\">\(styles)</styleSheet>"
        }
        types += "<Override PartName=\"/xl/workbook.xml\" ContentType=\"\(Spreadsheet.workbookType)\"/>"
        parts["[Content_Types].xml"] = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="xml" \
            ContentType="application/xml"/>\(types)</Types>
            """
        parts["_rels/.rels"] = """
            <Relationships xmlns="\(Self.package)"><Relationship Id="r1" Type="\(Self.rel)/officeDocument" \
            Target="xl/workbook.xml"/></Relationships>
            """
        parts["xl/workbook.xml"] = """
            <workbook xmlns="\(Self.main)" xmlns:r="\(Self.rel)">\(workbookPr)<sheets><sheet name="Data" sheetId="1" \
            r:id="s1"/></sheets></workbook>
            """
        parts["xl/_rels/workbook.xml.rels"] =
            "<Relationships xmlns=\"\(Self.package)\">\(relationships)</Relationships>"
        parts["xl/worksheets/sheet1.xml"] =
            "<worksheet xmlns=\"\(Self.main)\"><sheetData>\(rows)</sheetData>\(after)</worksheet>"
    }

    /// One row with one cell `A1`.
    init(cell: String, strings: [String]? = nil, styles: String? = nil) {
        self.init(rows: "<row r=\"1\">\(cell)</row>", strings: strings, styles: styles)
    }

    var bytes: [UInt8] {
        get throws {
            let entries = parts.sorted { $0.key < $1.key }.map { ZIPWriter.Entry.file($0.key, Data($0.value.utf8)) }
            return [UInt8](try ZIPWriter.write(entries))
        }
    }

    func read(limits: XLSXLimits = .default) throws -> XLSXWorkbook { try XLSXReader(limits: limits).read(bytes) }

    /// The value of `A1`.
    func value() throws -> XLSXValue { try #require(try read().sheets.first?.rows.first?.cells.first).value }

    func error(limits: XLSXLimits = .default) -> XLSXError? {
        do { _ = try read(limits: limits) } catch { return error as? XLSXError }
        return nil
    }

    static func styles(_ codes: String...) -> String {
        let formats = codes.enumerated().map { index, code in
            let escaped = code.replacing("&", with: "&amp;").replacing("\"", with: "&quot;").replacing(
                "<", with: "&lt;")
            return "<numFmt numFmtId=\"\(200 + index)\" formatCode=\"\(escaped)\"/>"
        }
        let styles = codes.indices.map { "<xf numFmtId=\"\(200 + $0)\"/>" }
        return "<numFmts>\(formats.joined())</numFmts><cellXfs><xf numFmtId=\"0\"/>\(styles.joined())</cellXfs>"
    }
}

func fixture(_ name: String) throws -> [UInt8] {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: "xlsx"))
    return [UInt8](try Data(contentsOf: url))
}

func number(_ text: String) throws -> XLSXValue { .number(try #require(XLSXNumber(text))) }
