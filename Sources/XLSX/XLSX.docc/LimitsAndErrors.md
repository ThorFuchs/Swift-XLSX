# Limits and Errors

Bounds for files from people you do not know, and errors that name the place.

## Limits

Every read has bounds. Exceeding one of them refuses the workbook with ``XLSXError/Code-swift.enum/limitExceeded``.

| Limit | Default |
|---|---|
| ``XLSXLimits/maxInputBytes`` | 32 MiB |
| ``XLSXLimits/maxEntries`` | 10,000 |
| ``XLSXLimits/maxPartBytes`` | 256 MiB |
| ``XLSXLimits/maxTotalBytes`` | 512 MiB |
| ``XLSXLimits/maxCompressionRatio`` | 200, for entries over 1 MiB |
| ``XLSXLimits/maxSheets`` | 1,000 |
| ``XLSXLimits/maxRowsPerSheet`` | 1,048,576 |
| ``XLSXLimits/maxCells`` | 5,000,000 |
| ``XLSXLimits/maxTextBytes`` | 1 MiB |

Choose smaller limits when you know your files:

```swift
let reader = XLSXReader(limits: XLSXLimits(maxInputBytes: 2 << 20, maxCells: 100_000))
```

## Errors

An ``XLSXError`` has a stable ``XLSXError/code-swift.property`` and, where they are known, the sheet, the cell, the part in
the archive and the line. Its message contains no cell values and no paths on the host.

| Code | Typical cause |
|---|---|
| ``XLSXError/Code-swift.enum/encryptedOrLegacyFile`` | an old `.xls` file, or a workbook with a password |
| ``XLSXError/Code-swift.enum/notAWorkbook`` | `.xlsb`, `.xlsm`, a template or another document |
| ``XLSXError/Code-swift.enum/invalidArchive``, ``XLSXError/Code-swift.enum/missingPart`` | a damaged or incomplete file |
| ``XLSXError/Code-swift.enum/malformedXML``, ``XLSXError/Code-swift.enum/invalidStructure`` | a program that wrote the format wrongly |
| ``XLSXError/Code-swift.enum/invalidValue`` | a cell whose value does not fit its type |
| ``XLSXError/Code-swift.enum/unsupported`` | content that the reader does not understand and will not ignore |

## Cancellation

A read stops with ``XLSXError/Code-swift.enum/cancelled`` when the surrounding task is cancelled.
