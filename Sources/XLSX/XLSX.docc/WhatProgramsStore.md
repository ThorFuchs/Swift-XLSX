# What Programs Store

The same content can look different in files from different programs.

## Overview

The reader shows the difference and leaves the decision to you. These cases come from workbooks saved by Microsoft Excel,
Apple Numbers, LibreOffice, openpyxl and XlsxWriter. They are in the tests of the package.

| Case | In the file | What to do |
|---|---|---|
| Binary rounding | `68.4` as `68.400000000000006` in Excel and `68.40000000000001` in openpyxl | Use ``XLSXNumber/roundedTo15Digits()``. |
| Leading zeros by format | `0017` can be the number `17` with the format `0000` | Store such IDs as text. |
| Booleans in LibreOffice | the formula `TRUE()` with the stored result `true` | Accept the stored result of this formula. |
| Results in openpyxl | formulas have no stored result | Open and save the file in Excel once. |
| Time behind a date | `46382.5` with a date format | ``XLSXDate/iso8601(in:)`` returns both. |
| Merged cells | only the first cell of the range has a value | Check ``XLSXSheet/mergedRanges``. |

## Apple Numbers

Numbers changes some content when it exports a workbook. The reader cannot see this, because the original is not in the
file.

- An error such as `NA()` becomes the plain number `0`. The formula `1/0` stays, but has no stored result.
- A time such as `06:45` can be stored one day later. The reader then reports `1900-01-01T06:45:00`.
- Tables are missing from ``XLSXSheet/tables``.
- Hidden sheets become visible, and a sheet named `Export Summary` comes first. Find sheets with
  ``XLSXWorkbook/sheet(named:)`` and not by their position.
