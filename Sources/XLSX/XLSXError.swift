// SPDX-License-Identifier: Apache-2.0

/// Why a workbook was refused.
///
/// A workbook is read completely or not at all, so an error never comes with a partial result. Messages describe the
/// problem and never contain cell values or paths on the host.
public struct XLSXError: Error, Sendable, Hashable, CustomStringConvertible {
    public enum Code: String, Sendable, Hashable, CaseIterable {
        /// The bytes are not a readable ZIP archive.
        case invalidArchive
        /// The file is an old binary workbook, or it is protected with a password.
        case encryptedOrLegacyFile
        /// The archive is not an `.xlsx` workbook, for example a document, a template or a workbook with macros.
        case notAWorkbook
        /// A part that the workbook refers to is missing.
        case missingPart
        /// A part is not well-formed XML.
        case malformedXML
        /// The XML is well-formed, but its content contradicts the format.
        case invalidStructure
        /// A cell has a value that does not fit its type.
        case invalidValue
        /// The file uses something that this reader does not understand and will not ignore.
        case unsupported
        /// A bound of ``XLSXLimits`` was exceeded.
        case limitExceeded
        /// The surrounding task was cancelled.
        case cancelled
    }

    public let code: Code
    public let message: String
    /// The part inside the archive, such as `xl/worksheets/sheet1.xml`.
    public let part: String?
    /// The 1-based line in the part, for XML errors.
    public let line: Int?
    /// The name of the sheet.
    public let sheet: String?
    public let cell: XLSXCellReference?

    public init(
        _ code: Code, _ message: String, part: String? = nil, line: Int? = nil, sheet: String? = nil,
        cell: XLSXCellReference? = nil
    ) {
        self.code = code
        self.message = message
        self.part = part
        self.line = line
        self.sheet = sheet
        self.cell = cell
    }

    public var description: String {
        var place: [String] = []
        if let sheet, let cell { place.append("\(sheet)!\(cell)") } else if let sheet { place.append(sheet) }
        if let part { place.append(line.map { "\(part):\($0)" } ?? part) }
        let suffix = place.isEmpty ? "" : " (\(place.joined(separator: ", ")))"
        return "\(code.rawValue): \(message)\(suffix)"
    }
}
