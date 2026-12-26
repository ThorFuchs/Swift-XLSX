// SPDX-License-Identifier: Apache-2.0

/// The bounds of one read. Exceeding any of them refuses the workbook.
public struct XLSXLimits: Sendable, Hashable {
    /// The bytes of the file.
    public var maxInputBytes: Int
    /// The entries in the archive.
    public var maxEntries: Int
    /// The unpacked bytes of one part.
    public var maxPartBytes: Int
    /// The unpacked bytes of all entries together.
    public var maxTotalBytes: Int
    /// The ratio of unpacked to packed bytes of one entry. Entries up to 1 MiB are not checked.
    ///
    /// Large, uniform sheets from LibreOffice and XlsxWriter reached 10 to 25. Only a long text repeated in every cell
    /// without shared strings came to 110.
    public var maxCompressionRatio: Int
    public var maxSheets: Int
    /// The rows of one sheet that are present in the file. Gaps do not count.
    public var maxRowsPerSheet: Int
    /// The cells of all sheets that are present in the file.
    public var maxCells: Int
    /// The UTF-8 bytes of one text.
    public var maxTextBytes: Int

    public init(
        maxInputBytes: Int = 32 << 20, maxEntries: Int = 10_000, maxPartBytes: Int = 256 << 20,
        maxTotalBytes: Int = 512 << 20, maxCompressionRatio: Int = 200, maxSheets: Int = 1_000,
        maxRowsPerSheet: Int = 1_048_576, maxCells: Int = 5_000_000, maxTextBytes: Int = 1 << 20
    ) {
        self.maxInputBytes = maxInputBytes
        self.maxEntries = maxEntries
        self.maxPartBytes = maxPartBytes
        self.maxTotalBytes = maxTotalBytes
        self.maxCompressionRatio = maxCompressionRatio
        self.maxSheets = maxSheets
        self.maxRowsPerSheet = maxRowsPerSheet
        self.maxCells = maxCells
        self.maxTextBytes = maxTextBytes
    }

    public static let `default` = XLSXLimits()

    var areValid: Bool {
        [
            maxInputBytes, maxEntries, maxPartBytes, maxTotalBytes, maxCompressionRatio, maxSheets, maxRowsPerSheet,
            maxCells, maxTextBytes,
        ].allSatisfy { $0 > 0 }
    }
}
