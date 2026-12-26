# Swift-XLSX

**A strict reader for `.xlsx` workbooks that hands on what the file stores and never guesses.**

Swift-XLSX reads the sheets of a workbook from memory into plain Swift values. The API can still change before 1.0.

- **Exact numbers.** A number is the decimal text in the file. It never passes through `Double`.
- **Dates are not numbers.** In a workbook a date is a number with a date format. The reader looks at the format and
  reports a date as its own case.
- **Nothing is silent.** Missing, blank and empty cells, formulas, errors and dates stay distinguishable. What the
  reader does not understand is an error with the sheet and the cell.
- **All or nothing.** A workbook is read completely or refused.
- **Safe on untrusted input.** Size, unpacking, rows, cells and texts have limits, and cancellation is honored. No macro
  runs, no formula is calculated and no link is followed.

## Usage

```swift
import XLSX

let workbook = try XLSXReader().read(bytes)          // bytes: [UInt8]
guard let sheet = workbook.sheet(named: "Products") else { return }

for row in sheet.rows {
    for cell in row.cells {
        switch cell.value {
        case .text(let text): print(cell.reference, text)                // A2 0017
        case .number(let number): print(cell.reference, number.text)     // C2 1.50
        case .date(let date): print(cell.reference, date.iso8601(in: workbook.dateSystem) ?? "no date")
        case .boolean(let flag): print(cell.reference, flag)
        case .error(let code): print(cell.reference, code)               // #N/A
        case .formula(let formula): print(cell.reference, formula.expression ?? "shared")
        case .empty: break                                               // only a format
        }
    }
}
```

An error is an `XLSXError` with a stable `code` and, where they are known, the sheet, the cell, the part in the archive
and the line.

## What programs store

Workbooks with the same content can differ. The reader shows the difference and leaves the decision to the caller.

| Case | In the file | What to do |
|---|---|---|
| Binary rounding | `68.4` can be stored as `68.400000000000006` or `68.40000000000001` | `number.roundedTo15Digits()`, only where you want it. It also changes whole numbers with more than 15 digits. |
| Spellings that JSON refuses | `+1`, `.5`, `5.` and `007` are valid numbers in the file | `number.jsonText` has the same value as a JSON number. |
| Leading zeros by format | `0017` can be the number `17` with the format `0000` | Store such IDs as text. The reader reports `17`. |
| Booleans from LibreOffice | the formula `TRUE()` with the stored result `true` | Decide whether to accept stored results of formulas. |
| Stored results | A result can be out of date or missing, for example in files from openpyxl | Check `cachedValue`. |
| Time behind a date | `46382.5` with a date format | `iso8601(in:)` returns both, `2026-12-26T12:00:00`. |
| Errors from Apple Numbers | `NA()` becomes the plain number `0`, and `1/0` has no stored result | The error is not in the file. Check such cells in Numbers. |
| Times from Apple Numbers | `06:45` can be stored one day later, as `1.28125` | The reader reports `1900-01-01T06:45:00`. |
| Sheets from Apple Numbers | An extra sheet `Export Summary`, no tables, hidden sheets become visible | Find sheets by name. |
| Merged cells | Only the first cell of the range has a value | Check `mergedRanges`. |

## Not supported

| Input | Result |
|---|---|
| `.xls`, or a workbook with a password | `encryptedOrLegacyFile` |
| `.xlsb`, `.xlsm`, templates and other documents | `notAWorkbook` |
| A number format that does not say reliably whether the cell is a date | `unsupported` |
| Chart sheets | not read, their names are in `otherSheets` |
| Writing, styles, comments, images, calculation | not offered |

## Limits

`XLSXLimits` bounds every read. The defaults allow a file of 32 MiB, 256 MiB for one unpacked part, 5 million cells and
unpacking to 200 times the packed size. Large, uniform test sheets from LibreOffice and XlsxWriter reached 10 to 25
times.

## Installation

```swift
.package(url: "https://github.com/ThorFuchs/Swift-XLSX.git", from: "0.1.0")
```

Swift 6.4 or later, macOS 15, iOS 18 and Linux. The only dependency is
[Swift-ZIP](https://github.com/ThorFuchs/Swift-ZIP), which uses the zlib of the system. On Linux install `zlib1g-dev`.

## Documentation

The [website](https://thorfuchs.github.io/Swift-XLSX/) has the guides and the API reference of the newest release. Xcode
shows the same pages with Product > Build Documentation. [Documentation/Site](Documentation/Site/README.md) explains how
the website is built.

## Tests

`swift test` needs no other program. The workbooks in `Tests/XLSXTests/Fixtures` were written by openpyxl, XlsxWriter and
LibreOffice with `Scripts/make-fixtures.py`. For `excel.xlsx` and `numbers.xlsx`, the output of `Scripts/make-template.py`
was opened in Microsoft Excel and Apple Numbers on a Mac and saved again. `excel.xlsx` was packed again without the name
of the user, the storage location and the document ID.

## License

Apache-2.0, see [LICENSE](LICENSE).
