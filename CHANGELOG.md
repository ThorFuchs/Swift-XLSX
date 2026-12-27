# Changelog

This project follows [Semantic Versioning](https://semver.org). Before 1.0, a minor release can change the API.

## 0.1.0

First release.

- `XLSXReader` reads `.xlsx` workbooks from memory: sheets, rows, cells, tables, merged ranges, defined names and the date
  system.
- Numbers keep their decimal text and never pass through `Double`. `roundedTo15Digits()` removes binary rounding on
  request, and `jsonText` spells a number for JSON.
- Dates, times and durations are recognized by their number format, in the 1900 and the 1904 date system.
- Missing, blank and empty cells, formulas with their stored result, errors and booleans stay distinguishable.
- A workbook is read completely or refused with an `XLSXError` that names the place. Every read has limits and can be
  cancelled.
- Tested with workbooks from Microsoft Excel, Apple Numbers, LibreOffice, openpyxl and XlsxWriter.
- macOS 15, iOS 18 and Linux with Swift 6.4. The only dependency is Swift-ZIP 0.1.0 or later, below 1.0.
