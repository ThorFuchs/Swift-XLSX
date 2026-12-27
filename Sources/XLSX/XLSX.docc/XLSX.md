# ``XLSX``

Read `.xlsx` workbooks strictly, exactly as they are stored.

## Overview

Swift-XLSX reads the sheets of a workbook from memory into plain Swift values. Numbers keep their decimal text, dates are
a case of their own, and formulas, errors, blank and missing cells stay distinguishable. What the reader does not
understand is an ``XLSXError``. It never guesses and never returns a part of a workbook.

```swift
import XLSX

let workbook = try XLSXReader().read(bytes)          // bytes: [UInt8]
for sheet in workbook.sheets {
    print(sheet.name, sheet.rows.count)
}
```

Writing workbooks, styles, comments, images and the calculation of formulas are not offered. Macros never run, and links
to other files are never followed.

## Topics

### Essentials

- <doc:GettingStarted>
- ``XLSXReader``
- ``XLSXWorkbook``
- ``XLSXSheet``
- ``XLSXRow``
- ``XLSXCell``

### Values

- <doc:CellValues>
- <doc:WhatProgramsStore>
- ``XLSXValue``
- ``XLSXNumber``
- ``XLSXDate``
- ``XLSXDateSystem``
- ``XLSXFormula``

### Places in a workbook

- ``XLSXCellReference``
- ``XLSXRange``
- ``XLSXTable``
- ``XLSXDefinedName``

### Limits and errors

- <doc:LimitsAndErrors>
- ``XLSXLimits``
- ``XLSXError``
