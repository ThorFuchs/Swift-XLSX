// SPDX-License-Identifier: Apache-2.0

/// Reads `.xlsx` workbooks from memory.
///
/// ```swift
/// let workbook = try XLSXReader().read(bytes)
/// for row in workbook.sheets[0].rows { print(row.number, row.cells.map(\.value)) }
/// ```
///
/// Macros are never run, formulas never calculated and links to other files never followed.
public struct XLSXReader: Sendable {
    public var limits: XLSXLimits

    public init(limits: XLSXLimits = .default) { self.limits = limits }

    /// Reads the whole workbook, or throws and returns nothing. Stops if the current task is cancelled.
    public func read(_ bytes: [UInt8]) throws(XLSXError) -> XLSXWorkbook {
        guard limits.areValid else { throw XLSXError(.limitExceeded, "every limit must be greater than zero") }
        return try WorkbookParser(package: OPCPackage(bytes, limits: limits), limits: limits).parse()
    }
}
